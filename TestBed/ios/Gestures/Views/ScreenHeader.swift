//
//  ScreenHeader.swift
//  TapCap
//
//  Created on 12/16/26.
//

import SwiftUI

/// A screen's title block: a colored kicker, a title, and a hint, with the dark/light button.
struct ScreenHeader: View {
    let kicker: String
    let title: String
    let hint: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(self.kicker.uppercased())
                .font(.system(.caption, design: .rounded, weight: .heavy))
                .tracking(1.5)
                .foregroundStyle(self.tint)

            Text(self.title)
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                .foregroundStyle(Theme.ink)

            Text(self.hint)
                .font(.system(.body, design: .rounded))
                .foregroundStyle(Theme.secondaryInk)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .topTrailing) {
            AppearanceButton()
        }
    }
}
