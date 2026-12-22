//
//  ChangedMark.swift
//  TapCap
//
//  Created on 12/20/26.
//

import SwiftUI

/// A setting's title. When the setting differs from the selected take's style (see `StyleDifferences`), a dot
/// follows it, and a button that puts it back to the take's. A setting that needs explaining has a ? button.
struct MarkedTitle: View {
    let title: LocalizedStringResource
    let isMarked: Bool
    var help: LocalizedStringResource? = nil
    var reset: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 5) {
            Text(self.title)

            if let help = self.help {
                HelpButton(help: help) {
                    Text(help)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(14)
                        .frame(width: 260, alignment: .leading)
                }
                .controlSize(.small)
                .foregroundStyle(.secondary)
            }

            if self.isMarked {
                Circle()
                    .fill(.orange)
                    .frame(width: 6, height: 6)
                    .help(.styleChangedHelp)
                    .accessibilityLabel(.styleChanged)

                if let reset = self.reset {
                    Button {
                        reset()
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                    }
                    .buttonStyle(.borderless)
                    .controlSize(.small)
                    .help(.styleResetSettingHelp)
                    .accessibilityLabel(.styleResetSetting(setting: String(localized: self.title)))
                }
            }
        }
    }
}
