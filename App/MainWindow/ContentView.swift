//
//  ContentView.swift
//  TapCap
//
//  Created on 12/17/26.
//

import AppKit
import SwiftUI

/// The app's window: the sidebar, the center, and the style panel, with what opens over them.
struct ContentView: View {
    let viewModel: AppViewModel
    @Bindable private var document: DocumentViewModel
    @Bindable private var recording: RecordingViewModel
    @Bindable private var takes: TakesViewModel
    @Bindable private var welcome: WelcomeViewModel
    @Bindable private var layout: CenterLayoutViewModel
    @Bindable private var styleEditor: StyleEditorViewModel
    @Environment(\.undoManager) private var undoManager

    var body: some View {
        NavigationSplitView {
            SidebarView(documentViewModel: self.document, devicesViewModel: self.viewModel.devices, recordingViewModel: self.recording,
                        layoutViewModel: self.viewModel.centerLayout, takesViewModel: self.takes)
                .navigationSplitViewColumnWidth(min: 220, ideal: 260)
        } detail: {
            // The style panel beside the center: a plain view of a fixed width, shown and hidden from the toolbar,
            // not an inspector. An inspector is a split view column, and on a window with no saved layout (a first
            // launch) its split view and the navigation split view's couldn't agree on the columns' sizes: the
            // layout looped until AppKit gave up and TapCap crashed.
            HStack(spacing: 0) {
                // The sidebar's edge, as the style panel has one.
                Divider()

                CenterView(viewModel: self.viewModel)
                    .frame(minWidth: 380, maxWidth: .infinity)

                if self.isShowingStylePanel {
                    HStack(spacing: 0) {
                        Divider()

                        StyleEditorView(viewModel: self.viewModel.styleEditor, previewViewModel: self.viewModel.stylePreview,
                                        takesViewModel: self.takes)
                            .frame(width: 420)
                    }
                    // Slides in from the window's edge, and back out, when shown or hidden from the button or the View
                    // menu (`Animation.stylePanel`). Opening a project just shows it.
                    .transition(.move(edge: .trailing))
                }
            }
            .clipped()
            // The panel's button at the window's trailing edge, pushed there by the spacer. Attached here, to the
            // detail column, so the items go in its part of the toolbar, where the spacer can fill the space. With no
            // project there's no panel, and no button.
            .toolbar {
                if self.document.canClose {
                    ToolbarSpacer(.flexible)

                    ToolbarItem {
                        self.stylePanelButton
                    }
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
        // Drop a TapCap file anywhere on the window to open its project, or a folder, Xcode project, or flow to
        // make one. A preset is added to the person's own.
        .dropDestination(for: URL.self) { urls, location in
            return self.viewModel.opened(urls: urls)
        }
        .alert(.existingProjectTitle(name: self.document.existingProject?.lastPathComponent ?? ""), isPresented: self.isShowingExistingProject) {
            Button(.existingProjectOpen) {
                self.document.openExistingProject()
            }

            Button(.commonCancel, role: .cancel) {
            }
        } message: {
            Text(.existingProjectMessage)
        }
        .sheet(item: self.$document.projectSettings) { projectSettings in
            ProjectSettingsSheet(viewModel: projectSettings)
                .interactiveDismissDisabled()
        }
        .alert(.appCliName, isPresented: self.isShowingMenuInstallMessage) {
            Button(.commonOk) {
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
        .errorAlert(message: self.$styleEditor.errorMessage)
        .alert(.recordLeftoverTitle, isPresented: self.$recording.isAskingToStopLeftover) {
            Button(self.recording.isPreview ? .previewLeftoverStop : .recordLeftoverStop) {
                self.recording.startTakeStoppingLeftover()
            }

            Button(.commonCancel, role: .cancel) {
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

    /// Whether the style panel is in the window: when it's wanted and a project is open. With no project there's no
    /// style to edit, so it isn't part of the layout at all.
    private var isShowingStylePanel: Bool {
        return self.layout.isStylePanelShown && self.document.canClose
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

            // Apart from the take's settings, on its own glass: it's the window's main action. (A ToolbarSpacer
            // doesn't separate items at the leading end.)
            ToolbarItem(placement: .navigation) {
                RecordTakeButton(recordingViewModel: self.recording, hasDevice: self.viewModel.devices.selectedID != nil)
            }
            .sharedBackgroundVisibility(.hidden)

            ToolbarItem(placement: .navigation) {
                PreviewTakeButton(recordingViewModel: self.recording, hasDevice: self.viewModel.devices.selectedID != nil)
            }
            .sharedBackgroundVisibility(.hidden)
        }
    }

    private var stylePanelButton: some View {
        Button {
            withAnimation(.stylePanel) {
                self.layout.toggleStylePanel()
            }
        } label: {
            Label(self.layout.isStylePanelShown ? .menuHideStylePanel : .menuShowStylePanel, systemImage: "sidebar.trailing")
        }
        .help(self.layout.isStylePanelShown ? .stylePanelHide : .stylePanelShow)
    }

    init(viewModel: AppViewModel) {
        self.viewModel = viewModel
        self.document = viewModel.document
        self.recording = viewModel.recording
        self.takes = viewModel.takes
        self.welcome = viewModel.welcome
        self.layout = viewModel.centerLayout
        self.styleEditor = viewModel.styleEditor
    }
}

extension Animation {

    /// The style panel sliding in or out, when it's shown or hidden by hand.
    static let stylePanel = Animation.easeOut(duration: 0.2)
}
