//
//  SettingSlider.swift
//  Adept
//
//  Created on 12/17/26.
//

import SwiftUI

/// A labeled slider with its value.
struct SettingSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var unit: String = ""

    var body: some View {
        LabeledContent {
            HStack {
                Slider(value: self.$value, in: self.range)

                Text(self.formatted)
                    .monospacedDigit()
                    .frame(width: 64, alignment: .trailing)
                    .foregroundStyle(.secondary)
            }
        } label: {
            Text(self.title)
        }
    }

    private var formatted: String {
        if self.unit == "px" {
            return "\(Int(self.value.rounded())) px"
        }

        let number = String(format: self.range.upperBound > 2 ? "%.2f" : "%.3f", self.value)
        return self.unit.isEmpty ? number : "\(number) \(self.unit)"
    }
}
