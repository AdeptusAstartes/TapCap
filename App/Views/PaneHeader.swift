//
//  PaneHeader.swift
//  TapCap
//
//  Created on 12/17/26.
//

import SwiftUI

/// A pane's title (what it's showing, or nothing yet), with a smaller line under it if it has one, and its own
/// controls at the trailing end, along its top.
struct PaneHeader<Trailing: View>: View {
    let title: String?
    var subtitle: String?

    /// Room kept free in the middle, for what's drawn over the header there. The title and the controls each get
    /// half of the rest, and what doesn't fit is shortened.
    var middleWidth: CGFloat = 0

    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                if let title = self.title {
                    Text(title)
                        .font(.title3.weight(.semibold))
                }

                if let subtitle = self.subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .lineLimit(1)
            .frame(maxWidth: self.sideWidth, alignment: .leading)

            // A plain spacer gives way to what's beside it; one with a frame, even an empty one, doesn't.
            if self.middleWidth > 0 {
                Spacer()
                    .frame(width: self.middleWidth)
            } else {
                Spacer()
            }

            HStack(spacing: 10) {
                self.trailing
            }
            .lineLimit(1)
            .frame(maxWidth: self.sideWidth, alignment: .trailing)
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

    // With the middle kept free, both sides are the same width, so it's in the center. Otherwise each is as wide as
    // what's in it.
    private var sideWidth: CGFloat? {
        return self.middleWidth > 0 ? .infinity : nil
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

        // The style panel's, at its width.
        PaneHeader(title: "Style Editor") {
            Text(.styleDifferent)
                .foregroundStyle(.orange)

            Button(.styleReset) {
            }
            .buttonStyle(.link)
        }
        .frame(width: 420)

        // As wide as the center gets in a small window, and in a narrower one than it can be.
        ForEach([760.0, 500.0, 400.0], id: \.self) { width in
            PaneHeader(title: "Dec 23, 2026 at 10:35:26 AM", subtitle: "In the current style", middleWidth: CenterModePicker.reservedWidth) {
                Button {
                } label: {
                    Label("Re-render", systemImage: "arrow.clockwise")
                }
            }
            .overlay {
                CenterModePicker(layoutViewModel: CenterLayoutViewModel(), devicesViewModel: DevicesViewModel())
            }
            .frame(width: width)
        }
    }
    .frame(width: 760)
}
