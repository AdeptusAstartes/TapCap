//
//  SettingsView.swift
//  TapCap
//
//  Created on 12/17/26.
//

import SwiftUI

/// TapCap ▸ Settings…, in tabs. The window is as tall as its tallest tab, so it stays the same size from tab to
/// tab, whatever settings they hold.
///
/// The tabs are a picker rather than a TabView: in a Settings window, macOS draws a TabView's selected tab in the
/// app's accent color, which nothing in SwiftUI changes.
struct SettingsView: View {
    let viewModel: SettingsViewModel
    @State private var tab = SettingsTab.general

    var body: some View {
        VStack(spacing: 0) {
            self.picker
                .padding(.top, 16)

            // Every tab is laid out, unseen, one on another, so together they're as tall as the tallest.
            ZStack {
                ForEach(SettingsTab.allCases, id: \.self) { tab in
                    self.settings(tab: tab)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .hidden()
            .overlay {
                self.settings(tab: self.tab)
            }
        }
        .frame(width: 600)
        // Grey controls: the accent color is for the main window.
        .tint(.gray)
    }

    @ViewBuilder
    private var picker: some View {
        let picker = Picker(.settingsTabs, selection: self.$tab) {
            ForEach(SettingsTab.allCases, id: \.self) { tab in
                Text(tab.title)
                    .tag(tab)
            }
        }
        .labelsHidden()
        .controlSize(.large)
        .fixedSize()

        // .tabs is the style for switching views, from macOS 27.
        if #available(macOS 27, *) {
            picker.pickerStyle(.tabs)
        } else {
            picker.pickerStyle(.segmented)
        }
    }

    private func settings(tab: SettingsTab) -> some View {
        Group {
            switch tab {
            case .general:
                GeneralSettings(viewModel: self.viewModel)

            case .liveView:
                LiveViewSettings(viewModel: self.viewModel)

            case .recording:
                RecordingSettings(viewModel: self.viewModel)
            }
        }
        .formStyle(.grouped)
    }
}

/// The tabs in Settings, in order.
private enum SettingsTab: CaseIterable {
    case general
    case liveView
    case recording

    var title: LocalizedStringResource {
        switch self {
        case .general:
            return .settingsGeneralTitle

        case .liveView:
            return .settingsLiveTitle

        case .recording:
            return .settingsRecordingTitle
        }
    }
}

/// How the app looks.
private struct GeneralSettings: View {
    @Bindable var viewModel: SettingsViewModel

    var body: some View {
        Form {
            Picker(.settingsAppearance, selection: self.$viewModel.appearance) {
                ForEach(SettingsViewModel.Appearance.allCases, id: \.self) { appearance in
                    Text(appearance.title)
                        .tag(appearance)
                }
            }
        }
    }
}

/// How the live view follows a take.
private struct LiveViewSettings: View {
    @Bindable var viewModel: SettingsViewModel

    var body: some View {
        Form {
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
        }
    }

    private var delayText: String {
        if self.viewModel.liveViewDelay == 0 {
            return String(localized: .settingsDelayNone)
        }

        return String(localized: .commonSeconds(number: self.viewModel.liveViewDelay.formatted(.number.precision(.fractionLength(2)))))
    }
}

/// What happens while a take records.
private struct RecordingSettings: View {
    @Bindable var viewModel: SettingsViewModel

    var body: some View {
        Form {
            Toggle(isOn: self.$viewModel.hidesSimulatorDuringAutomatedTakes) {
                HStack(spacing: 6) {
                    Text(.settingsHideSimulator)

                    HelpButton(help: .settingsHideSimulatorHelp) {
                        HideSimulatorHelp()
                    }
                }
            }
        }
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
