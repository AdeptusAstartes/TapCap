//
//  CenterModePicker.swift
//  TapCap
//
//  Created on 12/21/26.
//

import SwiftUI

/// The switcher in the middle of the toolbar: what the center shows. The device, live; the selected take's
/// rendered video; or that take previewed in the current style. Every one can always be picked, since a Mac
/// toolbar doesn't show an option as disabled: the center says what to do when there's nothing to show yet.
struct CenterModePicker: View {
    let layoutViewModel: CenterLayoutViewModel
    let devicesViewModel: DevicesViewModel

    var body: some View {
        let picker = Picker("Show", selection: self.mode) {
            ForEach(CenterLayoutViewModel.Mode.allCases, id: \.self) { mode in
                Text(self.title(of: mode))
                    .tag(mode)
            }
        }
        .labelsHidden()
        .fixedSize()
        .help("Show the device, the selected take's rendered video, or the take in the current style")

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

    private func title(of mode: CenterLayoutViewModel.Mode) -> String {
        switch mode {
        case .device:
            return self.devicesViewModel.selectedKind

        case .rendered:
            return "Rendered"

        case .preview:
            return "Preview"
        }
    }
}
