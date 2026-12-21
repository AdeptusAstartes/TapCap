//
//  TapCapApp.swift
//  TapCap
//
//  Created on 12/15/26.
//

import SwiftUI

@main
struct TapCapApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var viewModel = AppViewModel()

    var body: some Scene {
        // One window: TapCap has no documents to open side by side, and no tabs.
        Window("TapCap", id: "main") {
            ContentView(viewModel: self.viewModel)
                // Room for the sidebar, both panes and the fixed-width style panel; the window
                // can't be made narrower (windowResizability below), so nothing is cut off.
                .frame(minWidth: 1180, minHeight: 680)
                .preferredColorScheme(self.viewModel.settings.appearance.colorScheme)
                .task {
                    self.appDelegate.quitting = { [viewModel = self.viewModel] in
                        await viewModel.quitting()
                    }

                    await self.viewModel.start()

                    // After start, which reopens the last project, so a file double-clicked to launch TapCap wins.
                    self.appDelegate.opening = { [viewModel = self.viewModel] url in
                        viewModel.document.dropped(url: url)
                    }
                }
        }
        .defaultSize(width: 1440, height: 900)
        .windowResizability(.contentMinSize)
        .commands {
            TapCapCommands(documentViewModel: self.viewModel.document, recordingViewModel: self.viewModel.recording,
                          takesViewModel: self.viewModel.takes, centerLayoutViewModel: self.viewModel.centerLayout,
                          welcomeViewModel: self.viewModel.welcome)
        }

        // TapCap ▸ About TapCap, which opens it; it isn't listed in the Window menu or reopened at launch.
        Window("About TapCap", id: AboutView.windowID) {
            AboutView()
                .preferredColorScheme(self.viewModel.settings.appearance.colorScheme)
        }
        .windowResizability(.contentMinSize)
        .defaultPosition(.center)
        .restorationBehavior(.disabled)
        .commandsRemoved()

        // TapCap ▸ Settings… (⌘,)
        Settings {
            SettingsView(viewModel: self.viewModel.settings)
                .preferredColorScheme(self.viewModel.settings.appearance.colorScheme)
        }
    }
}
