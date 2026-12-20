//
//  TakesSection.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import SwiftUI

/// The open flow's or test's takes in the sidebar, newest first. Each take expands to its videos;
/// clicking the take plays the combined one.
struct TakesSection: View {
    let viewModel: TakesViewModel

    var body: some View {
        Section("Takes") {
            if self.viewModel.takes.isEmpty && self.viewModel.unreadableTakes.isEmpty {
                Text("No takes yet. Click Record Take.")
                    .foregroundStyle(.secondary)
            }

            ForEach(self.viewModel.takes) { take in
                DisclosureGroup(isExpanded: self.expansion(take: take)) {
                    ForEach(TakeVideo.allCases, id: \.self) { video in
                        TakeVideoRow(video: video, exists: take.has(video: video))
                            .tag(TakesViewModel.selectionID(take: take, video: video))
                            .contextMenu {
                                TakeVideoMenu(take: take, video: video, viewModel: self.viewModel)
                            }
                    }
                } label: {
                    TakeRow(take: take)
                        .tag(take.id)
                        .contextMenu {
                            TakeMenu(take: take, viewModel: self.viewModel)
                        }
                }
            }

            ForEach(self.viewModel.unreadableTakes) { take in
                UnreadableTakeRow(take: take)
                    .contextMenu {
                        UnreadableTakeMenu(take: take, viewModel: self.viewModel)
                    }
            }
        }
    }

    private func expansion(take: TakeSummary) -> Binding<Bool> {
        return Binding(
            get: {
                return self.viewModel.expandedTakes.contains(take.id)
            },
            set: { expanded in
                self.viewModel.setExpanded(take: take, expanded: expanded)
            }
        )
    }
}
