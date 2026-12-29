//
//  TapCapCommands.swift
//  TapCap
//
//  Created on 12/17/26.
//

import SwiftUI

/// The menu bar: About, opening and closing in File, a Take menu, the window's layout in View, and Help.
struct TapCapCommands: Commands {
    private static let helpURL = URL(string: "https://adeptusastartes.github.io/TapCap/")

    let documentViewModel: DocumentViewModel
    let recordingViewModel: RecordingViewModel
    let takesViewModel: TakesViewModel
    let centerLayoutViewModel: CenterLayoutViewModel
    let welcomeViewModel: WelcomeViewModel
    let updatesViewModel: UpdatesViewModel
    let styleEditorViewModel: StyleEditorViewModel
    let settingsViewModel: SettingsViewModel

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            AboutButton()
        }

        CommandGroup(after: .appInfo) {
            Button(.menuCheckForUpdates) {
                self.updatesViewModel.checkForUpdates()
            }
            .disabled(!self.updatesViewModel.isAvailable)

            Divider()

            // Also installs it again, pointing it at this copy of the app.
            Button(.menuInstallCLI) {
                Task {
                    await self.welcomeViewModel.installCommandLineToolFromMenu()
                }
            }
            .disabled(self.welcomeViewModel.isInstalling)

            AIAppsButtons(settingsViewModel: self.settingsViewModel)
        }

        CommandGroup(replacing: .newItem) {
            Button(.commonNewProject) {
                self.documentViewModel.chooseNewProject()
            }
            .keyboardShortcut("n")
            .disabled(self.recordingViewModel.isBusy)

            Button(.commonNewManualRecording) {
                self.documentViewModel.newManualRecording()
            }
            .keyboardShortcut("n", modifiers: [.command, .shift])
            .disabled(self.recordingViewModel.isBusy)

            Button(.commonOpenProject) {
                self.documentViewModel.chooseExistingProject()
            }
            .keyboardShortcut("o")
            .disabled(self.recordingViewModel.isBusy)

            Menu(.menuOpenRecent) {
                RecentPlacesItems(documentViewModel: self.documentViewModel)
            }
            .disabled(self.documentViewModel.recentPlaces.isEmpty || self.recordingViewModel.isBusy)

            Divider()

            Button(.menuProjectSettings) {
                self.documentViewModel.changeProjectSettings()
            }
            .disabled(!self.documentViewModel.canChangeProjectSettings || self.recordingViewModel.isBusy)

            Button(.menuCloseProject) {
                self.documentViewModel.close()
            }
            .disabled(!self.documentViewModel.canClose || self.recordingViewModel.isBusy)

            Divider()

            // Every style's, not just the one showing.
            Button(.menuImportPresets) {
                self.styleEditorViewModel.importPresets()
            }

            Button(.menuExportPresets) {
                self.styleEditorViewModel.exportPresets()
            }
            .disabled(self.styleEditorViewModel.customPresets.isEmpty)
        }

        CommandMenu(Text(.menuTake)) {
            Button(.recordTake) {
                Task {
                    await self.recordingViewModel.startTake()
                }
            }
            .keyboardShortcut("r")
            .disabled(!self.recordingViewModel.canTake)

            Button(.previewTake) {
                Task {
                    await self.recordingViewModel.startPreview()
                }
            }
            .keyboardShortcut("r", modifiers: [.command, .option])
            .disabled(!self.recordingViewModel.canPreview)

            Button(.recordStop) {
                self.recordingViewModel.stopTake()
            }
            .keyboardShortcut(".")
            .disabled(!self.recordingViewModel.canStop)

            Divider()

            // Never disabled: SwiftUI turns a menu item back on only once its menu is opened, and until then the
            // spacebar would do nothing.
            Button(.menuPlayPause) {
                self.takesViewModel.playOrPause(mode: self.centerLayoutViewModel.mode)
            }
            .keyboardShortcut(.space, modifiers: [])

            Button(.takeRerender) {
                self.takesViewModel.render()
            }
            .keyboardShortcut("r", modifiers: [.command, .shift])
            .disabled(!self.takesViewModel.canRender)
        }

        // Replaces Show Toolbar and Customize Toolbar…: the toolbar has nothing to customize.
        CommandGroup(replacing: .toolbar) {
            // What the center shows, as its switcher picks it, with a checkmark on the current one.
            self.modeToggle(mode: .device, shortcut: "1")
            self.modeToggle(mode: .rendered, shortcut: "2")
            self.modeToggle(mode: .preview, shortcut: "3")

            Divider()

            Button(self.centerLayoutViewModel.isOutputShown ? .menuHideOutput : .menuShowOutput) {
                self.centerLayoutViewModel.toggleOutput()
            }
            .keyboardShortcut("m", modifiers: [.command, .shift])

            Button(self.centerLayoutViewModel.isStylePanelShown ? .menuHideStylePanel : .menuShowStylePanel) {
                withAnimation(.stylePanel) {
                    self.centerLayoutViewModel.toggleStylePanel()
                }
            }
            .keyboardShortcut("0", modifiers: [.command, .option])
            .disabled(!self.documentViewModel.canClose)

            Divider()
        }

        CommandGroup(replacing: .help) {
            // Also where the TapCap CLI is installed again.
            Button(.menuWelcome) {
                self.welcomeViewModel.show()
            }

            Divider()

            if let url = Self.helpURL {
                Link(.menuHelp, destination: url)
            }
        }
    }

    private func modeToggle(mode: CenterLayoutViewModel.Mode, shortcut: KeyEquivalent) -> some View {
        return Toggle(isOn: self.isShowing(mode: mode)) {
            Text(mode.title)
        }
        .keyboardShortcut(shortcut)
        .disabled(!self.documentViewModel.canClose)
    }

    /// Whether the center shows a mode. Picking the current one again leaves it showing.
    private func isShowing(mode: CenterLayoutViewModel.Mode) -> Binding<Bool> {
        return Binding(
            get: {
                return self.centerLayoutViewModel.mode == mode
            },
            set: { showing in
                self.centerLayoutViewModel.show(mode: mode)
            }
        )
    }
}

/// The menu items for TapCap's MCP server and skill, which open Settings where they're added. A view, because only a
/// view can open Settings.
private struct AIAppsButtons: View {
    let settingsViewModel: SettingsViewModel
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button(.menuAddServer) {
            self.open()
        }

        Button(.menuAddSkill) {
            self.open()
        }
    }

    private func open() {
        self.settingsViewModel.tab = .aiApps
        self.openSettings()
    }
}
