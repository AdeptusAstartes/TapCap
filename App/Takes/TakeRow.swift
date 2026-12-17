//
//  TakeRow.swift
//  Adept
//
//  Created on 12/17/26.
//

import AdeptCore
import SwiftUI

/// A take: when it was recorded, whether its test passed, its touches and its simulator.
struct TakeRow: View {
    let take: TakeSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(self.take.recordingStart.formatted(date: .abbreviated, time: .standard))

            HStack(spacing: 6) {
                Image(systemName: self.resultSymbol)
                    .foregroundStyle(self.resultColor)

                Text("\(self.take.touches) touches · \(self.take.device)")

                if !self.take.isExported {
                    Text("· not rendered")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }

    private var resultSymbol: String {
        switch self.take.passed {
        case .some(true):
            return "checkmark.circle.fill"

        case .some(false):
            return "xmark.circle.fill"

        case .none:
            return "stop.circle.fill"
        }
    }

    private var resultColor: Color {
        switch self.take.passed {
        case .some(true):
            return .green

        case .some(false):
            return .red

        case .none:
            return .orange
        }
    }
}

/// What can be done with a take, on right-click.
struct TakeMenu: View {
    let take: TakeSummary
    let viewModel: TakesViewModel

    var body: some View {
        Button {
            self.viewModel.play(take: self.take)
        } label: {
            Label("Play", systemImage: "play")
        }

        Button {
            self.viewModel.render(take: self.take)
        } label: {
            Label(self.take.isExported ? "Re-render" : "Render", systemImage: "arrow.clockwise")
        }
        .disabled(!self.viewModel.canChangeTakes)

        Divider()

        Button {
            self.viewModel.showInFinder(url: self.take.folderURL)
        } label: {
            Label("Show in Finder", systemImage: "folder")
        }

        Button {
            self.viewModel.copyPath(of: self.take.folderURL)
        } label: {
            Label("Copy Path", systemImage: "doc.on.doc")
        }

        Divider()

        let takes = self.viewModel.takesToDelete(from: self.take)

        Button(role: .destructive) {
            Task {
                await self.viewModel.delete(takes: takes)
            }
        } label: {
            Label(takes.count > 1 ? "Move \(takes.count) Takes to Trash" : "Move to Trash", systemImage: "trash")
        }
        .disabled(!self.viewModel.canChangeTakes)
    }
}
