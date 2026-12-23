//
//  SwatchRow.swift
//  TapCap
//
//  Created on 12/16/26.
//

import SwiftUI

/// One color: its swatch, name, hex value, and number.
struct SwatchRow: View {
    let swatch: Swatch

    var body: some View {
        HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(hex: self.swatch.hex).gradient)
                .frame(width: 48, height: 48)

            VStack(alignment: .leading, spacing: 2) {
                Text(self.swatch.name)
                    .font(.system(.headline, design: .rounded))
                    .foregroundStyle(Theme.ink)

                Text(String(format: "#%06X", self.swatch.hex))
                    .font(.system(.subheadline, design: .monospaced))
                    .foregroundStyle(Theme.secondaryInk)
            }

            Spacer()

            Text(String(format: "%02d", self.swatch.number))
                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                .foregroundStyle(Theme.secondaryInk.opacity(0.6))
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 20).fill(Theme.surface))
    }
}
