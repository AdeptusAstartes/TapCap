//
//  UnreadableTakeRow.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import SwiftUI

/// A take that can't be read: its folder name and why, so it's never silently missing.
struct UnreadableTakeRow: View {
    let take: UnreadableTake

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(self.take.name, systemImage: "exclamationmark.triangle")
                .foregroundStyle(.secondary)

            Text(.takeUnreadable(reason: self.take.reason))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(3)
        }
        .padding(.vertical, 2)
    }
}

/// What can be done with a take that can't be read, on right-click.
struct UnreadableTakeMenu: View {
    let take: UnreadableTake
    let viewModel: TakesViewModel

    var body: some View {
        Button {
            self.viewModel.showInFinder(url: self.take.folder)
        } label: {
            Label(.takeShowInFinder, systemImage: "folder")
        }

        Divider()

        Button(role: .destructive) {
            Task {
                await self.viewModel.delete(unreadable: self.take)
            }
        } label: {
            Label(.takeMoveToTrash, systemImage: "trash")
        }
        .disabled(!self.viewModel.canChangeTakes)
    }
}
