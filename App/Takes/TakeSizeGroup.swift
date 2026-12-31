//
//  TakeSizeGroup.swift
//  TapCap
//
//  Created on 12/30/26.
//

import TapCapCore
import SwiftUI

/// One of a take's sizes, under the take, which expands to its videos. Clicking it plays the combined video at that size.
struct TakeSizeGroup: View {
    let take: TakeSummary

    /// Nil for the size the take was recorded.
    let output: VideoOutput?

    let viewModel: TakesViewModel

    @State private var isExpanded = false

    var body: some View {
        DisclosureGroup(isExpanded: self.$isExpanded) {
            TakeVideoRows(take: self.take, output: self.output, viewModel: self.viewModel)
        } label: {
            Label {
                Text(verbatim: TakesViewModel.sizeTitle(output: self.output))
            } icon: {
                Image(systemName: "folder")
                    .foregroundStyle(Color.raspberry)
            }
            .tag(TakesViewModel.selectionID(take: self.take, output: self.output))
            .dimmedWhenDisabled()
            .contextMenu {
                TakeVideoMenu(take: self.take, video: .combined, output: self.output, viewModel: self.viewModel)
            }
        }
    }
}

/// A take's three videos at one size.
struct TakeVideoRows: View {
    let take: TakeSummary
    let output: VideoOutput?
    let viewModel: TakesViewModel

    var body: some View {
        ForEach(TakeVideo.allCases, id: \.self) { video in
            TakeVideoRow(video: video, exists: self.take.has(video: video, output: self.output))
                .tag(TakesViewModel.selectionID(take: self.take, video: video, output: self.output))
                .dimmedWhenDisabled()
                .contextMenu {
                    TakeVideoMenu(take: self.take, video: video, output: self.output, viewModel: self.viewModel)
                }
        }
    }
}
