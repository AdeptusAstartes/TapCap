//
//  ScreenLayout.swift
//  TapCap
//
//  Created on 12/16/26.
//

import SwiftUI

/// Puts the header above the content in portrait, and beside it in landscape.
struct ScreenLayout<Content: View>: View {
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    let header: ScreenHeader
    @ViewBuilder let content: Content

    var body: some View {
        Group {
            if self.verticalSizeClass == .compact {
                HStack(alignment: .top, spacing: 32) {
                    self.header
                        .frame(width: 260)

                    self.content
                }
            } else {
                VStack(spacing: 24) {
                    self.header

                    self.content
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 16)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.background)
    }
}
