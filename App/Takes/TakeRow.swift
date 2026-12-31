//
//  TakeRow.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import SwiftUI

/// A take: when it was recorded, whether its test passed, how long it is, its touches, its device, and the style it
/// was rendered in.
struct TakeRow: View {
    let take: TakeSummary

    /// "Disc, Pop · #FF0000 · Ripple", or that it hasn't been rendered. Nil if it isn't known.
    let style: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(self.take.title)

            HStack(spacing: 6) {
                // No tooltip: the row says how the take ended in words, and a tooltip in a list row is hosted in an
                // AppKit view that sent the window's layout into a loop, crashing TapCap.
                Image(systemName: self.resultSymbol)
                    .foregroundStyle(self.resultColor)
                    .accessibilityLabel(self.resultHelp)

                Text(self.details)
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            TakeStyleLine(style: self.style)
        }
        .padding(.vertical, 2)
    }

    /// "Passed · 0:33 · 4 touches · iPhone 18 Pro". Takes from before durations were saved have none.
    private var details: String {
        let parts = [
            self.resultTitle,
            self.take.duration.map { duration in
                return Duration.seconds(duration).formatted(.time(pattern: .minuteSecond))
            },
            String(localized: .takeTouches(count: self.take.touches)),
            self.take.device
        ]

        return parts.compactMap { part in
            return part
        }.joined(separator: " · ")
    }

    /// How the take ended, beside its icon, so it reads without hovering.
    private var resultTitle: String {
        switch self.take.passed {
        case .some(true):
            return String(localized: .takePassed)

        case .some(false):
            return String(localized: .takeFailed)

        case .none:
            return String(localized: .takeStopped)
        }
    }

    private var resultHelp: LocalizedStringResource {
        switch self.take.passed {
        case .some(true):
            return .takePassedAccessibility

        case .some(false):
            return .takeFailedAccessibility

        case .none:
            return .takeStoppedAccessibility
        }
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
            Label(.takePlay, systemImage: "play")
        }

        Button {
            self.viewModel.render(take: self.take)
        } label: {
            Label(self.take.isExported ? .takeRerender : .takeRender, systemImage: "arrow.clockwise")
        }
        .disabled(!self.viewModel.canChangeTakes)

        Button {
            Task {
                await self.viewModel.duplicate(take: self.take)
            }
        } label: {
            Label(.takeDuplicate, systemImage: "plus.square.on.square")
        }
        .disabled(!self.viewModel.canChangeTakes)

        Divider()

        Button {
            self.viewModel.showInFinder(url: self.take.folderURL)
        } label: {
            Label(.takeShowInFinder, systemImage: "folder")
        }

        Button {
            self.viewModel.copyPath(of: self.take.folderURL)
        } label: {
            Label(.takeCopyPath, systemImage: "doc.on.doc")
        }

        Divider()

        let takes = self.viewModel.takesToDelete(from: self.take)

        Button(role: .destructive) {
            Task {
                await self.viewModel.delete(takes: takes)
            }
        } label: {
            Label(takes.count > 1 ? .takesMoveToTrash(count: takes.count) : .takeMoveToTrash, systemImage: "trash")
        }
        .disabled(!self.viewModel.canChangeTakes)
    }
}
