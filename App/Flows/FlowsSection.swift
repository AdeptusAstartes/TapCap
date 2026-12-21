//
//  FlowsSection.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import SwiftUI

/// A folder of Maestro flows: the ones Maestro would run for it, then the ones in its subfolders, closed
/// until they're wanted, since those are often only helpers for the others.
struct FlowsSection: View {
    let workspace: MaestroWorkspace
    let documentViewModel: DocumentViewModel

    var body: some View {
        Section(.flowsTitle(name: self.workspace.name)) {
            ForEach(self.workspace.flows, id: \.self) { flow in
                self.row(flow: flow, name: self.workspace.relativePath(of: flow))
            }

            ForEach(self.workspace.subfolders, id: \.name) { subfolder in
                FlowFolder(name: "\(subfolder.name) (\(subfolder.flows.count))", isOpen: self.contains(subfolder: subfolder)) {
                    ForEach(subfolder.flows, id: \.self) { flow in
                        self.row(flow: flow, name: flow.lastPathComponent)
                    }
                }
            }
        }
    }

    private func row(flow: URL, name: String) -> some View {
        TestRow(name: name, isOpen: flow == self.documentViewModel.flowURL) {
            self.documentViewModel.open(flow: flow)
        }
    }

    /// Whether the flow that's picked is in a subfolder, which is then open to start with.
    private func contains(subfolder: MaestroWorkspace.Subfolder) -> Bool {
        return subfolder.flows.contains { flow in
            return flow == self.documentViewModel.flowURL
        }
    }
}

/// A folder in the list that opens and closes.
private struct FlowFolder<Content: View>: View {
    let name: String
    @State private var isOpen: Bool
    @ViewBuilder let content: Content

    var body: some View {
        DisclosureGroup(isExpanded: self.$isOpen) {
            self.content
        } label: {
            Label {
                Text(self.name)
            } icon: {
                // The accent as controls show it, as in `TestRow`.
                Image(systemName: "folder")
                    .foregroundStyle(.accentIcon)
            }
        }
    }

    init(name: String, isOpen: Bool, @ViewBuilder content: () -> Content) {
        self.name = name
        self._isOpen = State(initialValue: isOpen)
        self.content = content()
    }
}
