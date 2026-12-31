//
//  SwipeView.swift
//  TapCap
//
//  Created on 12/16/26.
//

import os
import SwiftUI

/// A long list of color swatches to swipe through. Opened with the argument `sideways`, the list goes across instead of down.
struct SwipeView: View {
    private static let logger = Logger(subsystem: "com.example.gestures", category: "Scroll")

    private let isSideways = ProcessInfo.processInfo.arguments.contains("sideways")

    var body: some View {
        ScreenLayout(header: ScreenHeader(kicker: "Swipe", title: "Swipe the list", hint: "Thirty colors, top to bottom.", tint: Theme.swipe)) {
            ScrollView(self.isSideways ? .horizontal : .vertical) {
                if self.isSideways {
                    LazyHStack(spacing: 10) {
                        self.rows
                            .frame(width: 260)
                    }
                } else {
                    LazyVStack(spacing: 10) {
                        self.rows
                    }
                    .padding(.bottom, 16)
                }
            }
            .scrollIndicators(.hidden)
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .accessibilityIdentifier("swatchList")
            #if DEBUG
            .onScrollGeometryChange(for: CGPoint.self) { geometry in
                geometry.contentOffset
            } action: { _, offset in
                // How far the list has scrolled, for checking that a drag stops where it should.
                Self.logger.debug("scroll x=\(offset.x, format: .fixed(precision: 2)) y=\(offset.y, format: .fixed(precision: 2))")
            }
            #endif
        }
    }

    private var rows: some View {
        ForEach(Swatch.all) { swatch in
            SwatchRow(swatch: swatch)
        }
    }
}
