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
    @State private var settingsViewModel: SettingsViewModel

    init() {
        let editor = StyleEditorViewModel()
        let settings = SettingsViewModel()
        let document = DocumentViewModel(editor: editor)
        let playback = PlaybackViewModel()
        let takes = TakesViewModel(document: document, playback: playback, settings: settings)
        let liveSimulator = LiveSimulatorViewModel(editor: editor, settings: settings)

        document.fileOpened = {
            Task {
                await takes.refreshTakes()
            }
        }

        self._styleEditorViewModel = State(initialValue: editor)
        self._stylePreviewViewModel = State(initialValue: StylePreviewViewModel(editor: editor))
        takes.deviceChanged = { udid in
            document.uiTests.deviceChanged(udid: udid)

            Task {
                await liveSimulator.show(udid: udid)
            }
        }

        takes.takeBegan = { manual in
            liveSimulator.beginTake(manual: manual)
        }

        takes.recordingStarted = { time in
            liveSimulator.recordingStarted(at: time)
        }

        takes.touchArrived = { touch, id in
            liveSimulator.showTakeTouch(touch: touch, id: id)
        }

        takes.takeEnded = {
            liveSimulator.endTake()
        }

        self._liveSimulatorViewModel = State(initialValue: liveSimulator)
        self._documentViewModel = State(initialValue: document)
        self._playbackViewModel = State(initialValue: playback)
        self._takesViewModel = State(initialValue: takes)
        self._settingsViewModel = State(initialValue: settings)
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

        // Adept ▸ Settings… (⌘,)
        Settings {
            SettingsView(viewModel: self.settingsViewModel)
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
        // Drop a folder, flow, Xcode project or Adept file anywhere on the window to open it.
        .dropDestination(for: URL.self) { urls, location in
            guard let url = urls.first else {
                return false
            }

            self.documentViewModel.open(url: url)
            return true
        }
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button {
                    self.documentViewModel.chooseProject()
                } label: {
                    Label("Open Project…", systemImage: "folder")
                        .labelStyle(.titleAndIcon)
                }
                .help("Open the folder with your Maestro flows, or your Xcode project")
            }

            ToolbarItem(placement: .navigation) {
                Button {
                    self.documentViewModel.newManualRecording()
                } label: {
                    Label("New Manual Recording…", systemImage: "hand.tap")
                        .labelStyle(.titleAndIcon)
                }
                .help("Record touches you make yourself in the Simulator")
            }
        }
        .sheet(isPresented: self.$documentViewModel.isNamingManualRecording) {
            ManualRecordingSheet(documentViewModel: self.documentViewModel)
        }
        .fileImporter(isPresented: self.$documentViewModel.isChoosingFile,
                      allowedContentTypes: self.documentViewModel.isChoosingProject ? Self.projectTypes : Self.openableTypes) { result in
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
        .alert("Something is already running on this simulator", isPresented: self.$takesViewModel.isAskingToStopLeftover) {
            Button("Stop It and Take") {
                self.takesViewModel.startTakeStoppingLeftover()
            }

            Button("Cancel", role: .cancel) {
            }
        } message: {
            Text(self.takesViewModel.leftoverProblem)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { notification in
            self.appBecameActive()
        }
        .onChange(of: self.takesViewModel.selection) { oldSelection, selection in
            if selection.count == 1 {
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
            StartView(documentViewModel: self.documentViewModel)

        case .choosingFlow:
            self.message(title: "Pick a flow or UI test", text: "Choose what to record from the list on the left. UI tests are listed once they're built: click List Tests.", showsOpen: false)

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

                        OutputView(viewModel: self.takesViewModel)
                    }
                    .frame(minHeight: 120, idealHeight: 200)
                }
            } else {
                self.panes

                self.statusLine
            }
        }
    }

    /// Always under the panes: it opens the output drawer, and shows a take's progress.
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

    /// What a project starts from: a folder of flows, or an Xcode project or workspace.
    private static var projectTypes: [UTType] {
        var types: [UTType] = [.folder]

        for fileExtension in ["xcodeproj", "xcworkspace"] {
            if let type = UTType(filenameExtension: fileExtension) {
                types.append(type)
            }
        }

        return types
    }

    private static var openableTypes: [UTType] {
        var types: [UTType] = [.folder, .json]

        // Xcode projects and workspaces are packages: folders that open as one file.
        for fileExtension in ["xcodeproj", "xcworkspace"] {
            if let type = UTType(filenameExtension: fileExtension) {
                types.append(type)
            }
        }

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

            // The flow or UI test is picked in the sidebar; this only says which one will run.
            Text(self.documentViewModel.file?.targetName ?? "")
                .fontWeight(.semibold)
                .help(self.documentViewModel.file.map(Self.description(file:)) ?? "")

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
                .help(self.takesViewModel.selectedDeviceID == nil ? "Boot a simulator to record" : "Record it and draw its touches")
            }
        }
        .font(.title3)
        .controlSize(.large)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
    }

    // The flow's path, or the UI test and its project.
    private static func description(file: AdeptFile) -> String {
        switch file.settings.runner {
        case .maestro:
            return file.flowURL.path

        case .xcuitest:
            return "\(file.settings.test) in \(file.projectURL.lastPathComponent)"

        case .manual:
            return "Touches made by hand in the Simulator"
        }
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
            Button("New Manual Recording…") {
                self.documentViewModel.newManualRecording()
            }
            .keyboardShortcut("n")

            Button("Open Project…") {
                self.documentViewModel.chooseProject()
            }
            .keyboardShortcut("o")

            Button("Open File…") {
                self.documentViewModel.chooseFile()
            }
            .keyboardShortcut("o", modifiers: [.command, .shift])

            Menu("Open Recent") {
                RecentPlacesItems(documentViewModel: self.documentViewModel)
            }
            .disabled(self.documentViewModel.recentPlaces.isEmpty)

            Divider()

            Button("Close Project") {
                self.documentViewModel.close()
            }
            .disabled(!self.documentViewModel.canClose || self.takesViewModel.isBusy)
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

            Button(self.centerLayoutViewModel.isOutputShown ? "Hide Output" : "Show Output") {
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

    RecordBar(documentViewModel: document, takesViewModel: TakesViewModel(document: document, playback: PlaybackViewModel(), settings: SettingsViewModel()))
        .frame(width: 700)
}
