//
//  SwipeView.swift
//  TapCap
//
//  Created on 12/16/26.
//

import SwiftUI

/// A long list of color swatches to swipe through.
struct SwipeView: View {
    var body: some View {
        ScreenLayout(header: ScreenHeader(kicker: "Swipe", title: "Swipe the list", hint: "Thirty colors, top to bottom.", tint: Theme.swipe)) {
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(Swatch.all) { swatch in
                        SwatchRow(swatch: swatch)
                    }
                }
                .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .accessibilityIdentifier("swatchList")
        }
    }
}
