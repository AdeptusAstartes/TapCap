//
//  OutputsPopover.swift
//  TapCap
//
//  Created on 12/18/26.
//

import TapCapCore
import ColorSelector
import SwiftUI

/// What each take makes, in a popover from the toolbar's Outputs button: a checkbox for each output, the letterbox
/// color, around the screen where its shape doesn't fill the frame, and the click track. Saved in the project's TapCap file.
struct OutputsPopover: View {
    let documentViewModel: DocumentViewModel
    let devicesViewModel: DevicesViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(.outputsTitle)
                    .font(.headline)

                Text(.outputsSubtitle)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            OutputChoices(chosen: self.chosen, platforms: self.devicesViewModel.platforms, platform: self.devicesViewModel.takePlatform)

            Divider()

            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(.outputsLetterboxColor)

                    Text(.outputsLetterboxColorExplanation)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer()

                // No title: the row's own label names it.
                ColorSelector(nsColor: self.letterboxColor, arrowEdge: .bottom)
            }

            Divider()

            Toggle(isOn: self.clickTrack) {
                OutputChoiceLabel(title: .outputsClickTrack,
                                  detail: self.documentViewModel.hasBeat ? .outputsClickTrackDetail : .outputsClickTrackNoBeat)
            }
            .toggleStyle(.checkbox)
            .tint(.raspberry)
            .disabled(!self.documentViewModel.hasBeat)
            .accessibilityIdentifier("Click Track")
        }
        .padding(16)
        .frame(width: 320)
    }

    private var chosen: Binding<Set<VideoOutput>> {
        return Binding(
            get: {
                return Set(self.documentViewModel.outputs)
            },
            set: { chosen in
                for output in VideoOutput.allCases {
                    if chosen.contains(output) != self.documentViewModel.outputs.contains(output) {
                        self.documentViewModel.set(output: output, included: chosen.contains(output))
                    }
                }
            }
        )
    }

    private var clickTrack: Binding<Bool> {
        return Binding(
            get: {
                return self.documentViewModel.hasClickTrack
            },
            set: { isOn in
                self.documentViewModel.set(hasClickTrack: isOn)
            }
        )
    }

    private var letterboxColor: Binding<NSColor?> {
        return Binding(
            get: {
                let color = self.documentViewModel.letterboxColor
                return NSColor(srgbRed: color.red, green: color.green, blue: color.blue, alpha: 1)
            },
            set: { color in
                guard let color = color?.usingColorSpace(.sRGB) else {
                    return
                }

                self.documentViewModel.set(letterboxColor: RGBColor(red: color.redComponent, green: color.greenComponent, blue: color.blueComponent))
            }
        )
    }
}
