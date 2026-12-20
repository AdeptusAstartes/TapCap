//
//  OutputChoices.swift
//  TapCap
//
//  Created on 12/18/26.
//

import TapCapCore
import SwiftUI

/// What each take makes, as checkboxes: the original videos, at the size they were recorded, which are always
/// made, then each output. Used in the toolbar's Outputs popover and in the project's setup sheet.
struct OutputChoices: View {
    @Binding var chosen: Set<VideoOutput>

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: .constant(true)) {
                OutputChoiceLabel(title: Take.originalFolderName,
                                  detail: "The recording, the touch layer and the two combined, at the size they were recorded. Always made.")
            }
            .toggleStyle(.checkbox)
            .disabled(true)

            ForEach(VideoOutput.allCases, id: \.self) { output in
                Toggle(isOn: self.isChosen(output: output)) {
                    OutputChoiceLabel(title: output.title, detail: Self.detail(output: output))
                }
                .toggleStyle(.checkbox)
                .accessibilityIdentifier("Output \(output.rawValue)")
            }
        }
    }

    private static func detail(output: VideoOutput) -> String {
        switch output {
        case .appStorePreview:
            return "The same three at the size App Store Connect takes: 886×1920 from an iPhone, 1200×1600 from an iPad. Filled like iMovie does. iOS only."

        case .square:
            return "The same three at 1080×1080, letterboxed."

        case .widescreen:
            return "The same three at 1920×1080, letterboxed."
        }
    }

    private func isChosen(output: VideoOutput) -> Binding<Bool> {
        return Binding(
            get: {
                return self.chosen.contains(output)
            },
            set: { chosen in
                if chosen {
                    self.chosen.insert(output)
                } else {
                    self.chosen.remove(output)
                }
            }
        )
    }
}

/// An output's name, with its size or what it is under it.
private struct OutputChoiceLabel: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(self.title)

            Text(self.detail)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
