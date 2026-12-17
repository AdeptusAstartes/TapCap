//
//  SidebarView.swift
//  Adept
//
//  Created on 12/17/26.
//

import AdeptCore
import SwiftUI

/// The open folder's flows, UI tests and Android tests, and the takes of the one picked.
struct SidebarView: View {
    let documentViewModel: DocumentViewModel
    let devicesViewModel: DevicesViewModel
    @Bindable var takesViewModel: TakesViewModel

    var body: some View {
        List(selection: self.$takesViewModel.selection) {
            if let workspace = self.documentViewModel.workspace, !workspace.flows.isEmpty {
                Section("Flows in \(workspace.name)") {
                    ForEach(workspace.flows, id: \.self) { flow in
                        TestRow(name: workspace.relativePath(of: flow), isOpen: flow == self.documentViewModel.flowURL) {
                            self.documentViewModel.open(flow: flow)
                        }
                    }
                }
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
        .onDeleteCommand {
            Task {
                await self.takesViewModel.deleteSelectedTakes()
            }
        }
    }
}
