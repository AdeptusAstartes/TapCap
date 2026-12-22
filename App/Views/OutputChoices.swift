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
///
/// An output no take of the project can make isn't listed. One that only the chosen device's takes don't make is
/// dimmed and says so, but can still be changed, for takes on another device.
struct OutputChoices: View {
    @Binding var chosen: Set<VideoOutput>

    /// What the project can be recorded on.
    let platforms: [DevicePlatform]

    /// What the next take is recorded on, or nil if that isn't known.
    let platform: DevicePlatform?

    private var offered: [VideoOutput] {
        return VideoOutput.allCases.filter { output in
            return self.platforms.contains { platform in
                return output.isMade(platform: platform)
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: .constant(true)) {
                OutputChoiceLabel(title: .core(name: Take.originalFolderName),
                                  detail: .outputsOriginalDetail)
            }
            .toggleStyle(.checkbox)
            .disabled(true)

            ForEach(self.offered, id: \.self) { output in
                Toggle(isOn: self.isChosen(output: output)) {
                    self.label(output: output)
                }
                .toggleStyle(.checkbox)
                .accessibilityIdentifier("Output \(output.rawValue)")
            }
        }
        .tint(.raspberry)
    }

    private func label(output: VideoOutput) -> OutputChoiceLabel {
        // Only an App Store preview isn't made on every platform.
        if let platform = self.platform, !output.isMade(platform: platform) {
            return OutputChoiceLabel(title: Self.title(output: output), detail: .outputsAppStoreNotMade, isDimmed: true)
        }

        return OutputChoiceLabel(title: Self.title(output: output), detail: Self.detail(output: output))
    }

    /// The output's name. An App Store preview's says which devices it's for, so it isn't taken for a Google Play one.
    private static func title(output: VideoOutput) -> LocalizedStringResource {
        if output == .appStorePreview {
            return .outputsAppStoreTitle
        }

        return .core(name: output.title)
    }

    private static func detail(output: VideoOutput) -> LocalizedStringResource {
        switch output {
        case .appStorePreview:
            return .outputsAppStoreDetail

        case .square:
            return .outputsSquareDetail

        case .widescreen:
            return .outputsWidescreenDetail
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
    let title: LocalizedStringResource
    let detail: LocalizedStringResource
    var isDimmed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(self.title)
                .foregroundStyle(self.isDimmed ? .secondary : .primary)

            Text(self.detail)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
