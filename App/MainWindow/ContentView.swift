//
//  ContentView.swift
//  Adept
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

    var body: some View {
        NavigationSplitView {
            SidebarView(documentViewModel: self.document, devicesViewModel: self.viewModel.devices, takesViewModel: self.takes)
                .navigationSplitViewColumnWidth(min: 220, ideal: 260)
        } detail: {
            CenterView(viewModel: self.viewModel)
                .frame(minWidth: 380, maxWidth: .infinity)
                // The style panel is a fixed width, wide enough for all of it; the center takes the rest.
                .inspector(isPresented: self.$layout.isStylePanelShown) {
                    StyleEditorView(viewModel: self.viewModel.styleEditor, previewViewModel: self.viewModel.stylePreview)
                        .inspectorColumnWidth(420)
                }
        }
        .navigationTitle(self.document.title)
        .toolbar {
            self.toolbarItems
        }
        // Drop a folder, flow, Xcode project or Adept file anywhere on the window to open it.
        .dropDestination(for: URL.self) { urls, location in
            guard let url = urls.first else {
                return false
            }

            self.document.open(url: url)
            return true
        }
        .sheet(item: self.$document.projectSettings) { projectSettings in
            ProjectSettingsSheet(viewModel: projectSettings)
                .interactiveDismissDisabled()
        }
        .alert("adept command", isPresented: self.isShowingMenuInstallMessage) {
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
                self.document.open(url: url)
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
        .onChange(of: self.takes.selection) { oldSelection, selection in
            if selection.count == 1 {
                self.viewModel.centerLayout.showPlayer()
            }
        }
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
        ToolbarItem(placement: .navigation) {
            Button {
                self.document.chooseProject()
            } label: {
                Label("Open Project…", systemImage: "folder")
                    .labelStyle(.titleAndIcon)
            }
            .help("Open the folder with your Maestro flows, or your Xcode or Android project")
        }

        ToolbarItem(placement: .navigation) {
            Button {
                self.document.newManualRecording()
            } label: {
                Label("New Manual Recording…", systemImage: "hand.tap")
                    .labelStyle(.titleAndIcon)
            }
            .help("Record touches you make yourself")
        }

        ToolbarItem(placement: .primaryAction) {
            Button {
                self.layout.toggleStylePanel()
            } label: {
                Label(self.layout.isStylePanelShown ? "Hide Style Panel" : "Show Style Panel", systemImage: "sidebar.trailing")
            }
            .help(self.layout.isStylePanelShown ? "Hide the style panel" : "Show the style panel")
        }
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
