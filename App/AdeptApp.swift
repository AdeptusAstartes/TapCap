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
        WindowGroup("Adept") {
            ContentView(styleEditorViewModel: self.styleEditorViewModel, liveSimulatorViewModel: self.liveSimulatorViewModel,
                        documentViewModel: self.documentViewModel, playbackViewModel: self.playbackViewModel,
                        takesViewModel: self.takesViewModel)
                .frame(minWidth: 1100, minHeight: 680)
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
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return true
    }
}

struct ContentView: View {
    let styleEditorViewModel: StyleEditorViewModel
    let liveSimulatorViewModel: LiveSimulatorViewModel
    let documentViewModel: DocumentViewModel
    let playbackViewModel: PlaybackViewModel
    @Bindable var takesViewModel: TakesViewModel

    @State private var isOpening = false

    var body: some View {
        NavigationSplitView {
            TakesSidebar(viewModel: self.takesViewModel, documentViewModel: self.documentViewModel)
            .navigationSplitViewColumnWidth(min: 220, ideal: 260)
        } detail: {
            HSplitView {
                self.center
                    .frame(minWidth: 380)

                StyleEditorView(viewModel: self.styleEditorViewModel, liveSimulatorViewModel: self.liveSimulatorViewModel)
                    .frame(minWidth: 400, idealWidth: 460, maxWidth: 560)
            }
        }
        .navigationTitle(self.documentViewModel.title)
        .toolbar {
            self.toolbar
        }
        .fileImporter(isPresented: self.$isOpening, allowedContentTypes: Self.openableTypes) { result in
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

    @ViewBuilder
    private var openFlow: some View {
        if case .taking = self.takesViewModel.viewState {

            // The simulator live, with Maestro's touches drawn as they happen, beside its output.
            HSplitView {
                LiveSimulatorView(viewModel: self.liveSimulatorViewModel)
                    .frame(minWidth: 300)

                TakeRunView(viewModel: self.takesViewModel)
                    .frame(minWidth: 280)
            }
        } else if self.takesViewModel.isBusy {
            TakeRunView(viewModel: self.takesViewModel)
        } else if self.takesViewModel.selectedTakeID != nil {
            PlaybackView(viewModel: self.playbackViewModel, takesViewModel: self.takesViewModel)
        } else {
            VStack(spacing: 0) {
                FlowBar(documentViewModel: self.documentViewModel, takesViewModel: self.takesViewModel)

                Divider()

                LiveSimulatorView(viewModel: self.liveSimulatorViewModel)
            }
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
                    self.isOpening = true
                }
                .controlSize(.large)
                .keyboardShortcut("o")
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            Button {
                self.isOpening = true
            } label: {
                Label("Open", systemImage: "folder")
                    .labelStyle(.titleAndIcon)
            }
            .help("Open a Maestro workspace folder, a flow, or an Adept file")
        }

        ToolbarItemGroup(placement: .primaryAction) {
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
            .disabled(self.takesViewModel.isBusy)
            .help("The simulator to record")

            if case .taking = self.takesViewModel.viewState {
                Button {
                    self.takesViewModel.stopTake()
                } label: {
                    Label("Stop", systemImage: "stop.fill")
                        .labelStyle(.titleAndIcon)
                }
                .disabled(!self.takesViewModel.canStop)
                .help("Stop the take and keep what was recorded")
            } else {
                Button {
                    Task {
                        await self.takesViewModel.startTake()
                    }
                } label: {
                    Label("Record Take", systemImage: "record.circle")
                        .labelStyle(.titleAndIcon)
                }
                .disabled(!self.takesViewModel.canTake)
                .help("Record the flow and draw its touches")
            }

            Button {
                self.takesViewModel.export()
            } label: {
                Label("Re-render", systemImage: "arrow.clockwise")
                    .labelStyle(.titleAndIcon)
            }
            .disabled(!self.takesViewModel.canExport)
            .help("Render the selected take's touches.mov and preview.mp4 again, in the current style")
        }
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
struct FlowBar: View {
    let documentViewModel: DocumentViewModel
    let takesViewModel: TakesViewModel

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(self.documentViewModel.flowURL?.lastPathComponent ?? "")
                    .font(.headline)

                Text(self.documentViewModel.flowURL?.deletingLastPathComponent().path ?? "")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()

            if self.takesViewModel.selectedDeviceID == nil {
                Text("Boot a simulator to record.")
                    .foregroundStyle(.secondary)
            }

            Button {
                Task {
                    await self.takesViewModel.startTake()
                }
            } label: {
                Label("Record Take", systemImage: "record.circle")
            }
            .controlSize(.large)
            .buttonStyle(.borderedProminent)
            .tint(.red)
            .disabled(!self.takesViewModel.canTake)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}
