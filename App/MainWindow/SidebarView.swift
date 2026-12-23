//
//  SidebarView.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import SwiftUI

/// The open project's flows, UI tests, or Android tests, and the takes of the one picked.
struct SidebarView: View {
    let documentViewModel: DocumentViewModel
    let devicesViewModel: DevicesViewModel
    let layoutViewModel: CenterLayoutViewModel
    @Bindable var takesViewModel: TakesViewModel

    var body: some View {
        List(selection: self.$takesViewModel.selection) {
            ForEach(self.documentViewModel.workspaces, id: \.folder) { workspace in
                FlowsSection(workspace: workspace, documentViewModel: self.documentViewModel)
            }

            ForEach(self.documentViewModel.uiTests.projects) { project in
                UITestsSection(project: project, documentViewModel: self.documentViewModel, device: self.devicesViewModel.testSimulator)
            }

            ForEach(self.documentViewModel.androidTests.projects) { project in
                AndroidTestsSection(project: project, documentViewModel: self.documentViewModel)
            }

            if self.documentViewModel.file != nil {
                TakesSection(viewModel: self.takesViewModel)
            }
        }
        .listStyle(.sidebar)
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
