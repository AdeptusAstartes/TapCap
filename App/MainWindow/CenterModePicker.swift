//
//  CenterModePicker.swift
//  TapCap
//
//  Created on 12/21/26.
//

import SwiftUI

/// The switcher in the middle of the center's header that picks what it shows: the device, live; the selected take's
/// rendered video; or that take previewed in the current style. It's the app's main navigation, so it's large.
/// Each option is an icon (a segment can't show an icon and words together), named for VoiceOver, with a
/// tooltip that explains it in full. Every option can always be picked: when there's nothing to show yet, the
/// center says what to do.
struct CenterModePicker: View {
    let layoutViewModel: CenterLayoutViewModel
    let devicesViewModel: DevicesViewModel

    var body: some View {
        let picker = Picker("Show", selection: self.mode) {
            ForEach(CenterLayoutViewModel.Mode.allCases, id: \.self) { mode in
                Label(self.title(of: mode), systemImage: self.symbol(of: mode))
                    .labelStyle(.iconOnly)
                    // The selected icon in the accent color, lighter in dark mode, where the selected segment's grey
                    // would swallow it. Palette, because the control draws any other icon in its own color.
                    .symbolRenderingMode(mode == self.layoutViewModel.mode ? .palette : .monochrome)
                    .foregroundStyle(mode == self.layoutViewModel.mode ? AnyShapeStyle(.accentOnGlass) : AnyShapeStyle(.primary))
                    .font(.title3)
                    .help(self.explanation(of: mode))
                    .tag(mode)
            }
        }
        .labelsHidden()
        .controlSize(.extraLarge)
        .fixedSize()

        // .tabs is the style for switching views, from macOS 27.
        if #available(macOS 27, *) {
            picker.pickerStyle(.tabs)
        } else {
            picker.pickerStyle(.segmented)
        }
    }

    private var mode: Binding<CenterLayoutViewModel.Mode> {
        return Binding(
            get: {
                return self.layoutViewModel.mode
            },
            set: { mode in
                self.layoutViewModel.show(mode: mode)
            }
        )
    }

    private func symbol(of mode: CenterLayoutViewModel.Mode) -> String {
        switch mode {
        case .device:
            return self.devicesViewModel.selectedSymbol

        case .rendered:
            return "film"

        case .preview:
            return "paintbrush"
        }
    }

    private func explanation(of mode: CenterLayoutViewModel.Mode) -> String {
        switch mode {
        case .device:
            return String(localized: "The \(self.devicesViewModel.selectedDeviceKind), live, as a take will record it, with touches drawn in the current style. Click to tap, drag to swipe and hold for a long press, to try the style on touches of your own.")

        case .rendered:
            return String(localized: "The selected take's rendered video, exactly as it's saved: the recording with its touches drawn in the style it was rendered in.")

        case .preview:
            return String(localized: "The selected take's recording with its touches drawn live in the current style, to see a change to the style on a real take before you render it again.")
        }
    }

    private func title(of mode: CenterLayoutViewModel.Mode) -> String {
        switch mode {
        case .device:
            return self.devicesViewModel.selectedKind

        case .rendered, .preview:
            return String(localized: mode.title)
        }
    }
}
