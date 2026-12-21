//
//  TapCapCommands.swift
//  TapCap
//
//  Created on 12/17/26.
//

import SwiftUI

/// The menu bar: About, opening and closing in File, a Take menu, the window's layout in View, and Help.
struct TapCapCommands: Commands {
    private static let helpURL = URL(string: "https://github.com/AdeptusAstartes/TapCap#readme")

    let documentViewModel: DocumentViewModel
    let recordingViewModel: RecordingViewModel
    let takesViewModel: TakesViewModel
    let centerLayoutViewModel: CenterLayoutViewModel
    let welcomeViewModel: WelcomeViewModel

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            AboutButton()
        }

        // Also installs it again, pointing it at this copy of the app.
        CommandGroup(after: .appInfo) {
            Divider()

            Button("Install Command Line Tool…") {
                Task {
                    await self.welcomeViewModel.installCommandLineToolFromMenu()
                }
            }
            .disabled(self.welcomeViewModel.isInstalling)
        }

        CommandGroup(replacing: .newItem) {
            Button("New Project…") {
                self.documentViewModel.chooseNewProject()
            }
            .keyboardShortcut("n")

            Button("New Manual Recording…") {
                self.documentViewModel.newManualRecording()
            }
            .keyboardShortcut("n", modifiers: [.command, .shift])

            Button("Open Project…") {
                self.documentViewModel.chooseExistingProject()
            }
            .keyboardShortcut("o")

            Menu("Open Recent") {
                RecentPlacesItems(documentViewModel: self.documentViewModel)
            }
            .disabled(self.documentViewModel.recentPlaces.isEmpty)

            Divider()

            Button("Project Settings…") {
                self.documentViewModel.changeProjectSettings()
            }
            .disabled(!self.documentViewModel.canChangeProjectSettings || self.recordingViewModel.isBusy)

            Button("Close Project") {
                self.documentViewModel.close()
            }
            .disabled(!self.documentViewModel.canClose || self.recordingViewModel.isBusy)
        }

        CommandMenu("Take") {
            Button("Record Take") {
                Task {
                    await self.recordingViewModel.startTake()
                }
            }
            .keyboardShortcut("r")
            .disabled(!self.recordingViewModel.canTake)

            Button("Stop") {
                self.recordingViewModel.stopTake()
            }
            .keyboardShortcut(".")
            .disabled(!self.recordingViewModel.canStop)

            Divider()

            Button("Re-render") {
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

            Button(self.centerLayoutViewModel.isOutputShown ? "Hide Output" : "Show Output") {
                self.centerLayoutViewModel.toggleOutput()
            }
            .keyboardShortcut("m", modifiers: [.command, .shift])

            Button(self.centerLayoutViewModel.isStylePanelShown ? "Hide Style Panel" : "Show Style Panel") {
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
            Button("Welcome to TapCap") {
                self.welcomeViewModel.show()
            }

            Divider()

            if let url = Self.helpURL {
                Link("TapCap Help", destination: url)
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
