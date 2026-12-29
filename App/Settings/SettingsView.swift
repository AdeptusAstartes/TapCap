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
/// The tabs are a segmented picker, not the main window's grey `switcherStyle`: macOS draws the selected one in the
/// Mac's accent color, like the controls under it.
struct SettingsView: View {
    @Bindable var viewModel: SettingsViewModel
    let updatesViewModel: UpdatesViewModel

    var body: some View {
        @Bindable var maestro = self.viewModel.maestro
        @Bindable var androidSDK = self.viewModel.androidSDK

        VStack(spacing: 0) {
            self.picker
                .padding(.top, 16)

            // Every tab is laid out, unseen, one on another, so together they're as tall as the tallest.
            ZStack {
                ForEach(SettingsViewModel.Tab.allCases, id: \.self) { tab in
                    self.settings(tab: tab)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .hidden()
            .overlay {
                self.settings(tab: self.viewModel.tab)
            }
        }
        .frame(width: 600)
        .errorAlert(message: $maestro.errorMessage)
        .errorAlert(message: $androidSDK.errorMessage)
        .task {
            self.viewModel.androidSDK.load()
            await self.viewModel.maestro.load()
        }
        .task {
            await self.viewModel.aiApps.load()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { notification in
            Task {
                await self.viewModel.aiApps.refresh()
            }
        }
    }

    private var picker: some View {
        Picker(.settingsTabs, selection: self.$viewModel.tab) {
            ForEach(SettingsViewModel.Tab.allCases, id: \.self) { tab in
                Text(tab.title)
                    .tag(tab)
            }
        }
        .labelsHidden()
        .controlSize(.large)
        .fixedSize()
        .pickerStyle(.segmented)
    }

    private func settings(tab: SettingsViewModel.Tab) -> some View {
        Group {
            switch tab {
            case .general:
                GeneralSettings(viewModel: self.viewModel, updatesViewModel: self.updatesViewModel)

            case .liveView:
                LiveViewSettings(viewModel: self.viewModel)

            case .recording:
                RecordingSettings(viewModel: self.viewModel)

            case .tools:
                ToolsSettings(maestro: self.viewModel.maestro, androidSDK: self.viewModel.androidSDK)

            case .aiApps:
                AIAppsSettings(viewModel: self.viewModel.aiApps)
            }
        }
        .formStyle(.grouped)
    }
}

/// How the app looks, and whether it looks for new versions.
private struct GeneralSettings: View {
    @Bindable var viewModel: SettingsViewModel
    @Bindable var updatesViewModel: UpdatesViewModel

    var body: some View {
        Form {
            Picker(.settingsAppearance, selection: self.$viewModel.appearance) {
                ForEach(SettingsViewModel.Appearance.allCases, id: \.self) { appearance in
                    Text(appearance.title)
                        .tag(appearance)
                }
            }

            Toggle(isOn: self.$updatesViewModel.checksAutomatically) {
                Text(.settingsUpdatesAutomatic)

                // Says why the switch is off.
                if !self.updatesViewModel.isAvailable {
                    Text(.settingsUpdatesUnavailable)
                }
            }
            .disabled(!self.updatesViewModel.isAvailable)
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

/// What happens while a take records, and how its videos are made.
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

            Toggle(isOn: self.$viewModel.showsAgentTakes) {
                Text(.settingsShowAgentTakes)
                Text(.settingsShowAgentTakesExplanation)
            }

            Toggle(isOn: self.$viewModel.rendersAt60) {
                Text(.settingsRender60)
                Text(.settingsRender60Explanation)
            }
        }
    }
}

/// The tools TapCap runs that aren't part of it. Where each one is shows under it: two installs often say they're the
/// same version.
private struct ToolsSettings: View {
    @Bindable var maestro: MaestroViewModel
    @Bindable var androidSDK: AndroidSDKViewModel

    var body: some View {
        Form {
            ToolPicker(title: .settingsMaestro, details: self.maestro.details, isCustom: self.maestro.chosenPath != nil, choice: self.$maestro.choice)
                .disabled(self.maestro.isChecking)

            ToolPicker(title: .settingsAndroidSDK, details: self.androidSDK.details, isCustom: self.androidSDK.chosenPath != nil,
                       choice: self.$androidSDK.choice)
        }
    }
}

/// A tool's menu: found by TapCap, or chosen.
private struct ToolPicker: View {
    let title: LocalizedStringResource
    let details: String
    let isCustom: Bool
    @Binding var choice: ToolChoice

    var body: some View {
        Picker(selection: self.$choice) {
            Text(.settingsToolAutomatic)
                .tag(ToolChoice.automatic)

            if self.isCustom {
                Text(.settingsToolCustom)
                    .tag(ToolChoice.custom)
            }

            Divider()

            Text(.settingsToolChoose)
                .tag(ToolChoice.choose)
        } label: {
            Text(self.title)

            Text(self.details)
                .textSelection(.enabled)
        }
    }
}

/// TapCap in AI agents.
private struct AIAppsSettings: View {
    @Bindable var viewModel: AIAppsViewModel

    var body: some View {
        Form {
            AIAppsSection(viewModel: self.viewModel, part: .server)

            Section {
                LabeledContent(.aiAppsOther) {
                    Button(.aiAppsCopyConfiguration) {
                        self.viewModel.copyConfiguration()
                    }
                    .disabled(!self.viewModel.canAdd)
                }
            }

            AIAppsSection(viewModel: self.viewModel, part: .skill)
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
    SettingsView(viewModel: SettingsViewModel(), updatesViewModel: UpdatesViewModel())
}

#Preview("AI Agents") {
    let viewModel = SettingsViewModel()
    viewModel.tab = .aiApps
    return SettingsView(viewModel: viewModel, updatesViewModel: UpdatesViewModel())
}
