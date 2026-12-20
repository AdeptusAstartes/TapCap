//
//  PaneHeader.swift
//  TapCap
//
//  Created on 12/17/26.
//

import SwiftUI

/// A pane's name, what it's showing, and its own controls at the trailing end, along its top.
struct PaneHeader<Trailing: View>: View {
    let title: String
    let detail: String?
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: 8) {
            Text(self.title)
                .font(.title3.weight(.semibold))

            if let detail = self.detail {
                Text(detail)
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()

            HStack(spacing: 10) {
                self.trailing
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .labelStyle(.titleAndIcon)
        }
        .padding(.horizontal, 12)
        .frame(height: 46)
        .background(.bar)
        .overlay(alignment: .bottom) {
            Divider()
        }
    }
}

extension PaneHeader where Trailing == EmptyView {
    init(title: String, detail: String?) {
        self.init(title: title, detail: detail) {
            EmptyView()
        }
    }
}

#Preview("Pane headers") {
    VStack(spacing: 0) {
        PaneHeader(title: "Live Simulator", detail: "iPhone 18 Pro")

        PaneHeader(title: "Player", detail: "Dec 16, 2026 at 10:35:26 AM · Combined") {
            Button {
            } label: {
                Label("Re-render", systemImage: "arrow.clockwise")
            }

            Button {
            } label: {
                Label("Stacked", systemImage: "rectangle.split.1x2")
                    .labelStyle(.iconOnly)
            }

            Button {
            } label: {
                Label("Hide Player", systemImage: "xmark")
                    .labelStyle(.iconOnly)
            }
        }
    }
    .frame(width: 600)
}
