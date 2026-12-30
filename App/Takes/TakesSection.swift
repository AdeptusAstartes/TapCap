//
//  TakesSection.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import SwiftUI

/// The open flow's or test's takes in the sidebar, newest first. Each take expands to its videos and
/// copies; clicking the take plays the combined video, at the size it was recorded.
struct TakesSection: View {
    let viewModel: TakesViewModel

    var body: some View {
        Section(.takesTitle) {
            if self.viewModel.takes.isEmpty && self.viewModel.unreadableTakes.isEmpty {
                Text(.takesEmpty)
                    .foregroundStyle(.secondary)
            }

            ForEach(self.viewModel.originalTakes) { take in
                TakeGroup(take: take, viewModel: self.viewModel)
            }

            ForEach(self.viewModel.unreadableTakes) { take in
                UnreadableTakeRow(take: take)
                    .dimmedWhenDisabled()
                    .contextMenu {
                        UnreadableTakeMenu(take: take, viewModel: self.viewModel)
                    }
            }
        }
    }
}

/// A take in the sidebar, which expands to its videos, and then to its copies, which expand the same way. With more sizes
/// than its own, its videos are grouped by size.
private struct TakeGroup: View {
    let take: TakeSummary
    let viewModel: TakesViewModel

    var body: some View {
        DisclosureGroup(isExpanded: self.isExpanded) {
            let outputs = self.take.outputs

            if outputs.isEmpty {
                TakeVideoRows(take: self.take, output: nil, viewModel: self.viewModel)
            } else {
                TakeSizeGroup(take: self.take, output: nil, viewModel: self.viewModel)

                ForEach(outputs, id: \.self) { output in
                    TakeSizeGroup(take: self.take, output: output, viewModel: self.viewModel)
                }
            }

            ForEach(self.viewModel.copies(of: self.take)) { copy in
                TakeGroup(take: copy, viewModel: self.viewModel)
            }
        } label: {
            self.row
                .tag(self.take.id)
                .dimmedWhenDisabled()
                .contextMenu {
                    TakeMenu(take: self.take, viewModel: self.viewModel)
                }
        }
    }

    @ViewBuilder
    private var row: some View {
        let style = self.viewModel.styleTitle(of: self.take)

        if let copyNumber = self.take.copyNumber {
            TakeCopyRow(number: copyNumber, style: style)
        } else {
            TakeRow(take: self.take, style: style)
        }
    }

    private var isExpanded: Binding<Bool> {
        return Binding(
            get: {
                return self.viewModel.expandedTakes.contains(self.take.id)
            },
            set: { expanded in
                self.viewModel.setExpanded(take: self.take, expanded: expanded)
            }
        )
    }
}
