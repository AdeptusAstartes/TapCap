//
//  TakeVideoRow.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import SwiftUI

/// One of a take's videos, under the take.
struct TakeVideoRow: View {
    let video: TakeVideo
    let exists: Bool

    var body: some View {
        HStack {
            Label(self.video.title, systemImage: self.symbol)

            if !self.exists {
                Text(self.video == .recording ? "missing" : "not rendered")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .foregroundStyle(self.exists ? .primary : .secondary)
    }

    private var symbol: String {
        switch self.video {
        case .recording:
            return "video"

        case .touchOverlay:
            return "hand.tap"

        case .combined:
            return "film.stack"
        }
    }
}

/// What can be done with one of a take's videos, on right-click.
struct TakeVideoMenu: View {
    let take: TakeSummary
    let video: TakeVideo
    let viewModel: TakesViewModel

    var body: some View {
        let exists = self.take.has(video: self.video)
        let url = self.take.url(of: self.video)

        Button {
            self.viewModel.play(take: self.take, video: self.video)
        } label: {
            Label("Play", systemImage: "play")
        }
        .disabled(!exists)

        Button {
            self.viewModel.open(url: url)
        } label: {
            Label("Open in Default App", systemImage: "arrow.up.forward.app")
        }
        .disabled(!exists)

        Divider()

        Button {
            self.viewModel.showInFinder(url: url)
        } label: {
            Label("Show in Finder", systemImage: "folder")
        }
        .disabled(!exists)

        Button {
            self.viewModel.copyPath(of: url)
        } label: {
            Label("Copy Path", systemImage: "doc.on.doc")
        }
    }
}
