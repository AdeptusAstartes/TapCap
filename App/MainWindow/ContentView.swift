//
//  ContentView.swift
//  TapCap
//
//  Created on 12/17/26.
//

import AppKit
import SwiftUI

/// The app's window: the sidebar, the center and the style panel, with what opens over them.
struct ContentView: View {
    let viewModel: AppViewModel
    @Bindable private var document: DocumentViewModel
    @Bindable private var recording: RecordingViewModel
    @Bindable private var takes: TakesViewModel
    @Bindable private var welcome: WelcomeViewModel
    @Bindable private var layout: CenterLayoutViewModel
    @Environment(\.undoManager) private var undoManager

    var body: some View {
        NavigationSplitView {
            SidebarView(documentViewModel: self.document, devicesViewModel: self.viewModel.devices, takesViewModel: self.takes)
                .navigationSplitViewColumnWidth(min: 220, ideal: 260)
        } detail: {
            CenterView(viewModel: self.viewModel)
                .frame(minWidth: 380, maxWidth: .infinity)
        }
        // A full-height column beside the sidebar and the center, as Xcode's inspector is. A fixed width, wide
        // enough for all of it.
        .inspector(isPresented: self.$layout.isStylePanelShown) {
            StyleEditorView(viewModel: self.viewModel.styleEditor, previewViewModel: self.viewModel.stylePreview, takesViewModel: self.takes)
                .inspectorColumnWidth(420)
                // A line along its leading edge, so the touch preview's black never runs into the player's.
                .overlay(alignment: .leading) {
                    Rectangle()
                        .fill(.separator)
                        .frame(width: 1)
                        .ignoresSafeArea()
                }
                // Its button at the window's trailing edge, over the panel while it's open (see `toolbarItems`).
                .toolbar {
                    ToolbarSpacer(.flexible)

                    ToolbarItem {
                        self.stylePanelButton
                    }
                }
        }
        .navigationTitle(self.document.title)
        // Drawn by the toolbar itself instead (see `toolbarItems`), so the take's controls can follow it. The
        // Window menu still shows the title.
        .toolbar(removing: .title)
        .toolbar {
            self.toolbarItems
        }
        // Drop a TapCap file anywhere on the window to open its project, or a folder, Xcode project or flow to
        // make one.
        .dropDestination(for: URL.self) { urls, location in
            guard let url = urls.first else {
                return false
            }

            self.document.dropped(url: url)
            return true
        }
        .alert("“\(self.document.existingProject?.lastPathComponent ?? "")” is already a project", isPresented: self.isShowingExistingProject) {
            Button("Open It") {
                self.document.openExistingProject()
            }

            Button("Cancel", role: .cancel) {
            }
        } message: {
            Text("TapCap already has its settings and takes. Open it instead of making another?")
        }
        .sheet(item: self.$document.projectSettings) { projectSettings in
            ProjectSettingsSheet(viewModel: projectSettings)
                .interactiveDismissDisabled()
        }
        .alert("tapcap command", isPresented: self.isShowingMenuInstallMessage) {
            Button("OK") {
                self.welcome.menuInstallMessage = nil
            }
        } message: {
            Text(self.welcome.menuInstallMessage ?? "")
        }
        .sheet(isPresented: self.$welcome.isShown) {
            WelcomeView(viewModel: self.welcome)
                .errorAlert(message: self.$welcome.errorMessage)
        }
        .fileImporter(isPresented: self.$document.isChoosingFile, allowedContentTypes: self.document.openableTypes) { result in
            if case .success(let url) = result {
                self.document.chose(url: url)
            }
        }
        .errorAlert(message: self.$recording.errorMessage)
        .errorAlert(message: self.$takes.errorMessage)
        .alert("Something is already running on this device", isPresented: self.$recording.isAskingToStopLeftover) {
            Button("Stop It and Take") {
                self.recording.startTakeStoppingLeftover()
            }

            Button("Cancel", role: .cancel) {
            }
        } message: {
            Text(self.recording.leftoverProblem)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { notification in
            self.viewModel.becameActive()
        }
        .onAppear {
            self.viewModel.undoManager = self.undoManager
        }
        .onChange(of: self.undoManager) { oldManager, manager in
            self.viewModel.undoManager = manager
        }
        .onChange(of: self.takes.selection) { oldSelection, selection in
            if selection.count == 1 {
                self.viewModel.centerLayout.showPlayer()
            }
        }
    }

    private var isShowingExistingProject: Binding<Bool> {
        return Binding(
            get: {
                return self.document.existingProject != nil
            },
            set: { showing in
                if !showing {
                    self.document.existingProject = nil
                }
            }
        )
    }

    private var isShowingMenuInstallMessage: Binding<Bool> {
        return Binding(
            get: {
                return self.welcome.menuInstallMessage != nil
            },
            set: { showing in
                if !showing {
                    self.welcome.menuInstallMessage = nil
                }
            }
        )
    }

    @ToolbarContentBuilder
    private var toolbarItems: some ToolbarContent {
        // The project's name, then what a take puts out and what it's recorded on, then the window's main action,
        // all at the leading end and none over the style panel. Opening is in the File menu and on the start
        // screen. macOS puts its own title after leading items, hence this one.
        ToolbarItem(placement: .navigation) {
            Text(self.document.title)
                .font(.headline)
                .padding(.horizontal, 8)
        }
        .sharedBackgroundVisibility(.hidden)

        if self.document.canClose {
            ToolbarItem(placement: .navigation) {
                TakeSelector(documentViewModel: self.document, devicesViewModel: self.viewModel.devices, recordingViewModel: self.recording)
            }

            ToolbarItem(placement: .navigation) {
                RecordTakeButton(recordingViewModel: self.recording, hasDevice: self.viewModel.devices.selectedID != nil)
            }
        }

        // While the panel is open its button is in the panel's part of the toolbar, at the window's trailing edge.
        if !self.layout.isStylePanelShown {
            ToolbarSpacer(.flexible)

            ToolbarItem(placement: .primaryAction) {
                self.stylePanelButton
            }
        }
    }

    private var stylePanelButton: some View {
        Button {
            self.layout.toggleStylePanel()
        } label: {
            Label(self.layout.isStylePanelShown ? "Hide Style Panel" : "Show Style Panel", systemImage: "sidebar.trailing")
        }
        .help(self.layout.isStylePanelShown ? "Hide the style panel" : "Show the style panel")
    }

    init(viewModel: AppViewModel) {
        self.viewModel = viewModel
        self.document = viewModel.document
        self.recording = viewModel.recording
        self.takes = viewModel.takes
        self.welcome = viewModel.welcome
        self.layout = viewModel.centerLayout
    }
}
