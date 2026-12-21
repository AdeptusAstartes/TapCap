//
//  PaneHeader.swift
//  TapCap
//
//  Created on 12/17/26.
//

import SwiftUI

/// A pane's title (what it's showing, or nothing yet) and its own controls at the trailing end, along its
/// top.
struct PaneHeader<Trailing: View>: View {
    let title: String?
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: 8) {
            if let title = self.title {
                Text(title)
                    .font(.title3.weight(.semibold))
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
    init(title: String?) {
        self.init(title: title) {
            EmptyView()
        }
    }
}

#Preview("Pane headers") {
    VStack(spacing: 0) {
        PaneHeader(title: "iPhone 18 Pro")

        PaneHeader(title: "Dec 16, 2026 at 10:35:26 AM · Combined") {
            Button {
            } label: {
                Label("Re-render", systemImage: "arrow.clockwise")
            }
        }
    }
    .frame(width: 600)
}
