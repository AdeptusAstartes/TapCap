//
//  SettingSlider.swift
//  TapCap
//
//  Created on 12/17/26.
//

import SwiftUI

/// A labeled slider with its value.
struct SettingSlider: View {
    let title: LocalizedStringResource
    @Binding var value: Double
    let range: ClosedRange<Double>
    var unit: String = ""

    /// What it does, for the ? button after its title.
    var help: LocalizedStringResource? = nil

    /// Whether it differs from the selected take's style, which puts a dot after its title, and a button that
    /// resets it.
    var isMarked = false
    var reset: (() -> Void)? = nil

    var body: some View {
        LabeledContent {
            HStack {
                Slider(value: self.$value, in: self.range)
                    .tint(.raspberry)

                Text(self.formatted)
                    .monospacedDigit()
                    .frame(width: 64, alignment: .trailing)
                    .foregroundStyle(.secondary)
            }
        } label: {
            MarkedTitle(title: self.title, isMarked: self.isMarked, help: self.help, reset: self.reset)
        }
    }

    private var formatted: String {
        if self.unit == "px" {
            return String(localized: .commonPixels(number: "\(Int(self.value.rounded()))"))
        }

        let number = String(format: self.range.upperBound > 2 ? "%.2f" : "%.3f", self.value)

        if self.unit == "s" {
            return String(localized: .commonSeconds(number: number))
        }

        // "×" and "°" are the same in every language.
        return self.unit.isEmpty ? number : "\(number) \(self.unit)"
    }
}
