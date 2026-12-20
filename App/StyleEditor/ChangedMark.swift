//
//  ChangedMark.swift
//  TapCap
//
//  Created on 12/20/26.
//

import SwiftUI

/// A setting's title. When the setting differs from the selected take's style (see `StyleDifferences`), a dot
/// follows it, and a button that puts it back to the take's.
struct MarkedTitle: View {
    let title: String
    let isMarked: Bool
    var reset: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 5) {
            Text(self.title)

            if self.isMarked {
                Circle()
                    .fill(.orange)
                    .frame(width: 6, height: 6)
                    .help("Different from the selected take's style")
                    .accessibilityLabel("Changed")

                if let reset = self.reset {
                    Button {
                        reset()
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                    }
                    .buttonStyle(.borderless)
                    .controlSize(.small)
                    .help("Reset to the selected take's style")
                    .accessibilityLabel("Reset \(self.title)")
                }
            }
        }
    }
}
