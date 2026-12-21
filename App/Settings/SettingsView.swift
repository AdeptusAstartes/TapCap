//
//  SettingsView.swift
//  TapCap
//
//  Created on 12/17/26.
//

import SwiftUI

/// TapCap ▸ Settings…
struct SettingsView: View {
    @Bindable var viewModel: SettingsViewModel

    var body: some View {
        Form {
            Section {
                Picker(.settingsAppearance, selection: self.$viewModel.appearance) {
                    ForEach(SettingsViewModel.Appearance.allCases, id: \.self) { appearance in
                        Text(appearance.title)
                            .tag(appearance)
                    }
                }
            }

            Section {
                LabeledContent {
                    HStack {
                        Slider(value: self.$viewModel.liveViewDelay, in: SettingsViewModel.liveViewDelayRange, step: 0.05)
                            .frame(width: 200)

                        Text(self.delayText)
                            .monospacedDigit()
                            .frame(width: 64, alignment: .trailing)
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(.settingsDelay)

                        HelpButton(help: .settingsDelayHelp) {
                            LiveViewDelayHelp()
                        }
                    }
                }

                Text(.settingsDelayExplanation)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Toggle(isOn: self.$viewModel.hidesSimulatorDuringAutomatedTakes) {
                    HStack(spacing: 6) {
                        Text(.settingsHideSimulator)

                        HelpButton(help: .settingsHideSimulatorHelp) {
                            HideSimulatorHelp()
                        }
                    }
                }
            } header: {
                Text(.settingsLiveTitle)
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var delayText: String {
        if self.viewModel.liveViewDelay == 0 {
            return String(localized: .settingsDelayNone)
        }

        return String(localized: .commonSeconds(number: self.viewModel.liveViewDelay.formatted(.number.precision(.fractionLength(2)))))
    }
}

/// Hiding the Simulator explained.
private struct HideSimulatorHelp: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(.settingsHideSimulator)
                .font(.headline)

            Text(.settingsHideSimulatorHelpWhy)

            Text(.settingsHideSimulatorHelpWhat)
        }
        .font(.callout)
        .fixedSize(horizontal: false, vertical: true)
        .padding(16)
        .frame(width: 380)
    }
}

/// The live view delay explained: what it does, and what no delay and a delay each cost.
private struct LiveViewDelayHelp: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(.settingsDelay)
                .font(.headline)

            Text(.settingsDelayHelpIntro)

            Text(.settingsDelayNone)
                .font(.subheadline.weight(.semibold))

            Text(.settingsDelayHelpNoDelay)

            Text(.settingsDelayHelpDelayTitle)
                .font(.subheadline.weight(.semibold))

            Text(.settingsDelayHelpDelay)

            Text(.settingsDelayHelpAdvice)
                .foregroundStyle(.secondary)
        }
        .font(.callout)
        .fixedSize(horizontal: false, vertical: true)
        .padding(16)
        .frame(width: 380)
    }
}

#Preview {
    SettingsView(viewModel: SettingsViewModel())
}
