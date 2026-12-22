//
//  StyleTiles.swift
//  TapCap
//
//  Created on 12/22/26.
//

import TapCapCore
import SwiftUI

/// The styles, each as a picture of itself with its name; clicking one picks it. Four to a row, so more styles
/// make more rows.
struct StyleTiles: View {
    let viewModel: StyleEditorViewModel

    @Environment(\.colorScheme) private var colorScheme

    private static let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)

    var body: some View {
        LazyVGrid(columns: Self.columns, spacing: 10) {
            ForEach(IndicatorKind.allCases, id: \.self) { kind in
                StyleTile(title: kind.localizedTitle, picture: self.viewModel.picture(kind: kind, isDark: self.colorScheme == .dark), isSelected: kind == self.viewModel.kind) {
                    self.viewModel.select(kind: kind)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

private struct StyleTile: View {
    let title: String
    let picture: CGImage?
    let isSelected: Bool
    let select: () -> Void

    var body: some View {
        Button {
            self.select()
        } label: {
            VStack(spacing: 5) {
                // The gray only shows if the picture couldn't be drawn.
                Color.secondary.opacity(0.2)
                    .aspectRatio(1.25, contentMode: .fit)
                    .overlay {
                        if let picture = self.picture {
                            Image(decorative: picture, scale: 1)
                                .resizable()
                                .scaledToFit()
                        }
                    }
                    .clipShape(.rect(cornerRadius: 8))
                    .overlay {
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(self.isSelected ? Color.raspberry : Color.secondary.opacity(0.3), lineWidth: self.isSelected ? 2.5 : 1)
                    }

                Text(self.title)
                    .foregroundStyle(self.isSelected ? .primary : .secondary)
                    .lineLimit(1)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(self.title)
        .accessibilityAddTraits(self.isSelected ? .isSelected : [])
    }
}
