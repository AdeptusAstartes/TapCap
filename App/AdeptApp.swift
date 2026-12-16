//
//  AdeptApp.swift
//  Adept
//
//  Created on 12/15/26.
//

import AdeptCore
import AppKit
import SwiftUI
import UniformTypeIdentifiers

@main
struct AdeptApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    // The app's view models, created once and handed to the views.
    @State private var styleEditorViewModel: StyleEditorViewModel
    @State private var stylePreviewViewModel: StylePreviewViewModel
    @State private var centerLayoutViewModel = CenterLayoutViewModel()
    @State private var liveSimulatorViewModel: LiveSimulatorViewModel
    @State private var documentViewModel: DocumentViewModel
    @State private var playbackViewModel: PlaybackViewModel
    @State private var takesViewModel: TakesViewModel

    init() {
        let editor = StyleEditorViewModel()
        let document = DocumentViewModel(editor: editor)
        let playback = PlaybackViewModel()
        let takes = TakesViewModel(document: document, playback: playback)
        let liveSimulator = LiveSimulatorViewModel(editor: editor)

        document.fileOpened = {
            Task {
                await takes.refreshTakes()
            }
        }

        self._styleEditorViewModel = State(initialValue: editor)
        self._stylePreviewViewModel = State(initialValue: StylePreviewViewModel(editor: editor))
        takes.deviceChanged = { udid in
            Task {
                await liveSimulator.show(udid: udid)
            }
        }

        takes.takeBegan = {
            liveSimulator.beginTake()
        }

        takes.recordingStarted = { time in
            liveSimulator.recordingStarted(at: time)
        }

        takes.touchArrived = { touch in
            liveSimulator.showTakeTouch(touch: touch)
        }

        takes.takeEnded = {
            liveSimulator.endTake()
        }

        self._liveSimulatorViewModel = State(initialValue: liveSimulator)
        self._documentViewModel = State(initialValue: document)
        self._playbackViewModel = State(initialValue: playback)
        self._takesViewModel = State(initialValue: takes)
    }

    var body: some Scene {
        // One window: Adept has no documents to open side by side, and no tabs.
        Window("Adept", id: "main") {
            ContentView(styleEditorViewModel: self.styleEditorViewModel, stylePreviewViewModel: self.stylePreviewViewModel,
                        centerLayoutViewModel: self.centerLayoutViewModel, liveSimulatorViewModel: self.liveSimulatorViewModel,
                        documentViewModel: self.documentViewModel, playbackViewModel: self.playbackViewModel,
                        takesViewModel: self.takesViewModel)
                // Room for the sidebar, both panes and the fixed-width style panel; the window
                // can't be made narrower (windowResizability below), so nothing is cut off.
                .frame(minWidth: 1180, minHeight: 680)
                .task {
                    self.documentViewModel.openLast()
                    await self.takesViewModel.refreshDevices()

                    // With no simulator booted, the Live Simulator shows a blank screen.
                    if self.takesViewModel.selectedDeviceID == nil {
                        await self.liveSimulatorViewModel.show(udid: nil)
                    }
                }
        }
        .defaultSize(width: 1440, height: 900)
        .windowResizability(.contentMinSize)
        .commands {
            AdeptCommands(documentViewModel: self.documentViewModel, takesViewModel: self.takesViewModel,
                          centerLayoutViewModel: self.centerLayoutViewModel)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {

    // No window tabs, so View has no Show Tab Bar or Show All Tabs.
    func applicationWillFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return true
    }
}

struct ContentView: View {
    let styleEditorViewModel: StyleEditorViewModel
    let stylePreviewViewModel: StylePreviewViewModel
    let centerLayoutViewModel: CenterLayoutViewModel
    let liveSimulatorViewModel: LiveSimulatorViewModel
    @Bindable var documentViewModel: DocumentViewModel
    let playbackViewModel: PlaybackViewModel
    @Bindable var takesViewModel: TakesViewModel

    var body: some View {
        NavigationSplitView {
            TakesSidebar(viewModel: self.takesViewModel, documentViewModel: self.documentViewModel)
            .navigationSplitViewColumnWidth(min: 220, ideal: 260)
        } detail: {
            // The style panel is a fixed width, wide enough for all of it; the center takes the rest.
            HStack(spacing: 0) {
                self.center
                    .frame(minWidth: 380, maxWidth: .infinity)

                Divider()

                StyleEditorView(viewModel: self.styleEditorViewModel, previewViewModel: self.stylePreviewViewModel)
                    .frame(width: 420)
            }
        }
        .navigationTitle(self.documentViewModel.title)
        .fileImporter(isPresented: self.$documentViewModel.isChoosingFile, allowedContentTypes: Self.openableTypes) { result in
            if case .success(let url) = result {
                self.documentViewModel.open(url: url)
            }
        }
        .alert("Adept", isPresented: self.errorShowing) {
            Button("OK") {
                self.takesViewModel.errorMessage = nil
            }
        } message: {
            Text(self.takesViewModel.errorMessage ?? "")
        }
        .alert("A Maestro driver is already running", isPresented: self.$takesViewModel.isAskingToStopDriver) {
            Button("Stop It and Take") {
                self.takesViewModel.startTakeStoppingDriver()
            }

            Button("Cancel", role: .cancel) {
            }
        } message: {
            Text("Maestro Studio, the Maestro MCP or an earlier run left a driver running on this simulator. The take would fail (\"iOS driver not ready in time\") unless it's stopped.")
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { notification in
            self.appBecameActive()
        }
        .onChange(of: self.takesViewModel.selection) { oldSelection, selection in
            if selection != nil {
                self.centerLayoutViewModel.showPlayer()
            }
        }
    }

    /// What to open, the take or export in progress, the selected take playing, or the flow ready
    /// to record over the live simulator.
    @ViewBuilder
    private var center: some View {
        switch self.documentViewModel.viewState {
        case .none:
            self.message(title: "Open a Maestro workspace",
                         text: "Pick the folder with your Maestro flows (the one Maestro Studio opens), or a single flow .yaml file.",
                         showsOpen: true)

        case .choosingFlow:
            self.message(title: "Pick a flow", text: "Choose the flow to record from the list on the left.", showsOpen: false)

        case .failed(let message):
            self.message(title: "Couldn't open that", text: message, showsOpen: true)

        case .open:
            self.openFlow
        }
    }

    /// The Live Simulator and the player in panes of their own, side by side or stacked, each
    /// scaling its video to fit. During a take or a render, the player's pane shows its progress.
    private var openFlow: some View {
        VStack(spacing: 0) {
            RecordBar(documentViewModel: self.documentViewModel, takesViewModel: self.takesViewModel)

            Divider()

            if self.centerLayoutViewModel.isOutputShown {
                VSplitView {
                    self.panes
                        .frame(minHeight: 240)

                    VStack(spacing: 0) {
                        self.statusLine

                        MaestroOutputView(viewModel: self.takesViewModel)
                    }
                    .frame(minHeight: 120, idealHeight: 200)
                }
            } else {
                self.panes

                self.statusLine
            }
        }
    }

    /// Always under the panes: it opens the Maestro output drawer, and shows a take's progress.
    @ViewBuilder
    private var statusLine: some View {
        Divider()

        TakeStatusLine(viewModel: self.takesViewModel, layoutViewModel: self.centerLayoutViewModel)
    }

    @ViewBuilder
    private var panes: some View {
        VStack(spacing: 0) {
            if !self.showsSecondPane {
                self.liveSimulatorPane
            } else if self.centerLayoutViewModel.isStacked {
                VSplitView {
                    self.liveSimulatorPane
                        .frame(minHeight: 200)

                    self.secondPane
                        .frame(minHeight: 200)
                }
            } else {
                HSplitView {
                    self.liveSimulatorPane
                        .frame(minWidth: 190)

                    self.secondPane
                        .frame(minWidth: 190)
                }
            }
        }
    }

    private var liveSimulatorPane: some View {
        VStack(spacing: 0) {
            PaneHeader(title: "Live Simulator", detail: self.liveSimulatorViewModel.deviceName) {
                if !self.showsSecondPane {
                    Button {
                        self.centerLayoutViewModel.togglePlayer()
                    } label: {
                        Label("Show Player", systemImage: "play.rectangle")
                    }
                    .help("Show the player beside the Live Simulator")
                }
            }

            LiveSimulatorView(viewModel: self.liveSimulatorViewModel)
        }
    }

    // A render in progress always shows; otherwise the player, if it's showing.
    private var showsSecondPane: Bool {
        return self.takesViewModel.viewState == .exporting || self.centerLayoutViewModel.isPlayerShown
    }

    private var secondPane: some View {
        VStack(spacing: 0) {
            PaneHeader(title: "Player", detail: self.takesViewModel.playingDescription) {
                Button {
                    self.takesViewModel.export()
                } label: {
                    Label("Re-render", systemImage: "arrow.clockwise")
                }
                .disabled(!self.takesViewModel.canExport)
                .help("Render this take's touch overlay and combined video again, in the current style")

                Button {
                    self.centerLayoutViewModel.toggleStacked()
                } label: {
                    Label(self.centerLayoutViewModel.isStacked ? "Side by Side" : "Stacked",
                          systemImage: self.centerLayoutViewModel.isStacked ? "rectangle.split.2x1" : "rectangle.split.1x2")
                        .labelStyle(.iconOnly)
                }
                .help(self.centerLayoutViewModel.isStacked ? "Put the player beside the Live Simulator" : "Put the player under the Live Simulator (for landscape videos)")

                Button {
                    self.centerLayoutViewModel.togglePlayer()
                } label: {
                    Label("Hide Player", systemImage: "xmark")
                        .labelStyle(.iconOnly)
                }
                .disabled(self.takesViewModel.viewState == .exporting)
                .help("Hide the player, so the Live Simulator gets the whole center")
            }

            self.player
        }
    }

    @ViewBuilder
    private var player: some View {
        if self.takesViewModel.viewState == .exporting {
            RenderProgressView(viewModel: self.takesViewModel)
        } else if self.takesViewModel.selectedTakeID != nil {
            PlaybackView(viewModel: self.playbackViewModel, takesViewModel: self.takesViewModel)
        } else {
            Text("Select a take to play it.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func message(title: String, text: String, showsOpen: Bool) -> some View {
        VStack(spacing: 14) {
            Text(title)
                .font(.title2.weight(.semibold))

            Text(text)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 440)

            if showsOpen {
                Button("Open…") {
                    self.documentViewModel.chooseFile()
                }
                .controlSize(.large)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var errorShowing: Binding<Bool> {
        return Binding {
            return self.takesViewModel.errorMessage != nil
        } set: { showing in
            if !showing {
                self.takesViewModel.errorMessage = nil
            }
        }
    }

    private static var openableTypes: [UTType] {
        var types: [UTType] = [.folder, .json]

        if let yaml = UTType(filenameExtension: "yaml") {
            types.append(yaml)
        }

        if let yml = UTType(filenameExtension: "yml") {
            types.append(yml)
        }

        return types
    }

    /// Picks up edits made to the Adept file elsewhere, and simulators booted or shut down.
    private func appBecameActive() {
        self.documentViewModel.reloadIfChanged()

        Task {
            await self.takesViewModel.refreshDevices()
        }
    }
}

/// The open flow and the button that records it.
/// A pane's name, what it's showing, and its own controls at the trailing end, along its top.
struct PaneHeader<Trailing: View>: View {
    let title: String
    let detail: String?
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: 8) {
            Text(self.title)
                .font(.title3.weight(.semibold))

            if let detail = self.detail {
                Text(detail)
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()

            HStack(spacing: 10) {
                self.trailing
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .labelStyle(.titleAndIcon)
        }
        .padding(.horizontal, 12)
        .frame(height: 46)
        .background(.bar)
        .overlay(alignment: .bottom) {
            Divider()
        }
    }
}

extension PaneHeader where Trailing == EmptyView {
    init(title: String, detail: String?) {
        self.init(title: title, detail: detail) {
            EmptyView()
        }
    }
}

/// What Record Take will do, as a sentence: "Record <flow> on [simulator]  ● Record Take". The
/// flow is chosen in the sidebar.
struct RecordBar: View {
    let documentViewModel: DocumentViewModel
    @Bindable var takesViewModel: TakesViewModel

    var body: some View {
        HStack(spacing: 10) {
            Text("Record")
                .foregroundStyle(.secondary)

            // The flow is picked in the sidebar; this only says which one will run.
            Text(self.documentViewModel.flowURL.map(Self.name(flow:)) ?? "")
                .fontWeight(.semibold)
                .help(self.documentViewModel.flowURL?.path ?? "")

            Text("on")
                .foregroundStyle(.secondary)

            Picker("Simulator", selection: self.$takesViewModel.selectedDeviceID) {
                if self.takesViewModel.devices.isEmpty {
                    Text("No simulator booted")
                        .tag(String?.none)
                }

                ForEach(self.takesViewModel.devices) { device in
                    Text(device.name)
                        .tag(Optional(device.udid))
                }
            }
            .labelsHidden()
            .fixedSize()
            .disabled(self.takesViewModel.isBusy)
            .help("The simulator to record")

            if case .taking = self.takesViewModel.viewState {
                Button {
                    self.takesViewModel.stopTake()
                } label: {
                    Label("Stop", systemImage: "stop.fill")
                        .frame(minWidth: 110)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!self.takesViewModel.canStop)
                .help("Stop the take and keep what was recorded")
            } else {
                Button {
                    Task {
                        await self.takesViewModel.startTake()
                    }
                } label: {
                    Label("Record Take", systemImage: "record.circle")
                        .frame(minWidth: 110)
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .disabled(!self.takesViewModel.canTake)
                .help(self.takesViewModel.selectedDeviceID == nil ? "Boot a simulator to record" : "Record the flow and draw its touches")
            }
        }
        .font(.title3)
        .controlSize(.large)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
    }

    // A flow's name without ".yaml".
    private static func name(flow: URL) -> String {
        return flow.deletingPathExtension().lastPathComponent
    }
}

#Preview("Pane headers") {
    VStack(spacing: 0) {
        PaneHeader(title: "Live Simulator", detail: "iPhone 18 Pro")

        PaneHeader(title: "Player", detail: "Dec 16, 2026 at 10:35:26 AM · Combined") {
            Button {
            } label: {
                Label("Re-render", systemImage: "arrow.clockwise")
            }

            Button {
            } label: {
                Label("Stacked", systemImage: "rectangle.split.1x2")
                    .labelStyle(.iconOnly)
            }

            Button {
            } label: {
                Label("Hide Player", systemImage: "xmark")
                    .labelStyle(.iconOnly)
            }
        }
    }
    .frame(width: 600)
}

/// The menu bar: File ▸ Open…, a Take menu, the center's layout in View, and Help.
struct AdeptCommands: Commands {
    let documentViewModel: DocumentViewModel
    let takesViewModel: TakesViewModel
    let centerLayoutViewModel: CenterLayoutViewModel

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Open…") {
                self.documentViewModel.chooseFile()
            }
            .keyboardShortcut("o")
        }

        CommandMenu("Take") {
            Button("Record Take") {
                Task {
                    await self.takesViewModel.startTake()
                }
            }
            .keyboardShortcut("r")
            .disabled(!self.takesViewModel.canTake)

            Button("Stop") {
                self.takesViewModel.stopTake()
            }
            .keyboardShortcut(".")
            .disabled(!self.takesViewModel.canStop)

            Divider()

            Button("Re-render") {
                self.takesViewModel.export()
            }
            .keyboardShortcut("r", modifiers: [.command, .shift])
            .disabled(!self.takesViewModel.canExport)
        }

        // Replaces Show Toolbar and Customize Toolbar…: the toolbar has nothing to customize.
        CommandGroup(replacing: .toolbar) {
            Button(self.centerLayoutViewModel.isPlayerShown ? "Hide Player" : "Show Player") {
                self.centerLayoutViewModel.togglePlayer()
            }
            .keyboardShortcut("p", modifiers: [.command, .option])

            Button(self.centerLayoutViewModel.isStacked ? "Player Beside Live Simulator" : "Player Under Live Simulator") {
                self.centerLayoutViewModel.toggleStacked()
            }

            Button(self.centerLayoutViewModel.isOutputShown ? "Hide Maestro Output" : "Show Maestro Output") {
                self.centerLayoutViewModel.toggleOutput()
            }
            .keyboardShortcut("m", modifiers: [.command, .shift])

            Divider()
        }

        CommandGroup(replacing: .help) {
            Button("Adept Help") {
                if let url = URL(string: "https://github.com/AdeptusAstartes/Adept#readme") {
                    NSWorkspace.shared.open(url)
                }
            }
        }
    }
}

#Preview("Record bar") {
    let editor = StyleEditorViewModel()
    let document = DocumentViewModel(editor: editor)

    RecordBar(documentViewModel: document, takesViewModel: TakesViewModel(document: document, playback: PlaybackViewModel()))
        .frame(width: 700)
}
