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

    /// Whether it's been changed (see `StyleDifferences`), which puts a reset arrow before its value.
    let isChanged: Bool
    let reset: () -> Void

    var body: some View {
        LabeledContent {
            HStack {
                Slider(value: self.$value, in: self.range)
                    .tint(.raspberry)

                ResetButton(title: self.title, isChanged: self.isChanged, reset: self.reset)

                Text(self.formatted)
                    .monospacedDigit()
                    .frame(width: 64, alignment: .trailing)
                    .foregroundStyle(.secondary)
            }
        } label: {
            SettingTitle(title: self.title, help: self.help)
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
