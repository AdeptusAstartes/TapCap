//
//  SettingRow.swift
//  TapCap
//
//  Created on 12/22/26.
//

import SwiftUI

/// A setting in the style panel: what it is on the left, and on the right its control, with a reset arrow before it
/// once it's been changed (`StyleDifferences` says from what). `SettingSlider` is the same with a slider.
struct SettingRow<Control: View>: View {
    let title: LocalizedStringResource
    var help: LocalizedStringResource? = nil
    let isChanged: Bool
    let reset: () -> Void
    @ViewBuilder let control: Control

    var body: some View {
        LabeledContent {
            HStack {
                ResetButton(title: self.title, isChanged: self.isChanged, reset: self.reset)
                self.control
            }
        } label: {
            SettingTitle(title: self.title, help: self.help)
        }
    }
}

/// A setting's name, with a ? button that explains it if it needs explaining.
struct SettingTitle: View {
    let title: LocalizedStringResource
    var help: LocalizedStringResource? = nil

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
        }
    }
}

/// Puts a setting back to what it was. It's the only sign that the setting has been changed, so it shows only then,
/// but it always takes up its space, so nothing moves when it appears.
struct ResetButton: View {
    let title: LocalizedStringResource
    let isChanged: Bool
    let reset: () -> Void

    var body: some View {
        Button {
            self.reset()
        } label: {
            Image(systemName: "arrow.counterclockwise")
        }
        .buttonStyle(.borderless)
        .controlSize(.small)
        .foregroundStyle(.secondary)
        .help(.styleResetSettingHelp)
        .accessibilityLabel(.styleResetSetting(setting: String(localized: self.title)))
        .opacity(self.isChanged ? 1 : 0)
        .disabled(!self.isChanged)
        .accessibilityHidden(!self.isChanged)
    }
}
