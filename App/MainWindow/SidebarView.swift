//
//  SidebarView.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import SwiftUI

/// The open project's flows, UI tests, or Android tests, and the takes of the one picked. Another can't be picked while
/// a take, preview, or render is running, since that belongs to the one it was started with.
struct SidebarView: View {
    let documentViewModel: DocumentViewModel
    let devicesViewModel: DevicesViewModel
    let recordingViewModel: RecordingViewModel
    let layoutViewModel: CenterLayoutViewModel
    @Bindable var takesViewModel: TakesViewModel

    var body: some View {
        List(selection: self.$takesViewModel.selection) {
            ForEach(self.documentViewModel.workspaces, id: \.folder) { workspace in
                FlowsSection(workspace: workspace, documentViewModel: self.documentViewModel)
            }
            .disabled(self.recordingViewModel.isBusy)

            ForEach(self.documentViewModel.uiTests.projects) { project in
                UITestsSection(project: project, documentViewModel: self.documentViewModel, device: self.devicesViewModel.testSimulator)
            }
            .disabled(self.recordingViewModel.isBusy)

            ForEach(self.documentViewModel.androidTests.projects) { project in
                AndroidTestsSection(project: project, documentViewModel: self.documentViewModel)
            }
            .disabled(self.recordingViewModel.isBusy)

            if self.documentViewModel.file != nil {
                // The arrow keys still move through a list that's disabled.
                TakesSection(viewModel: self.takesViewModel)
                    .selectionDisabled(!self.takesViewModel.canPickTakes)
            }
        }
        .listStyle(.sidebar)
        // On the list itself: on its rows, it still lets takes be clicked, and their menus open.
        .disabled(!self.takesViewModel.canPickTakes)
        // With the focus, as after picking a take, the list keeps the spacebar from Take ▸ Play/Pause.
        .onKeyPress(.space) {
            self.takesViewModel.playOrPause(mode: self.layoutViewModel.mode)
            return .handled
        }
        .onDeleteCommand {
            Task {
                await self.takesViewModel.deleteSelectedTakes()
            }
        }
    }
}
