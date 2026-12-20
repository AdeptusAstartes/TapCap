//
//  AdeptApp.swift
//  Adept
//
//  Created on 12/15/26.
//

import SwiftUI

@main
struct AdeptApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var viewModel = AppViewModel()

    var body: some Scene {
        // One window: Adept has no documents to open side by side, and no tabs.
        Window("Adept", id: "main") {
            ContentView(viewModel: self.viewModel)
                // Room for the sidebar, both panes and the fixed-width style panel; the window
                // can't be made narrower (windowResizability below), so nothing is cut off.
                .frame(minWidth: 1180, minHeight: 680)
                .task {
                    self.appDelegate.quitting = { [viewModel = self.viewModel] in
                        await viewModel.quitting()
                    }

                    await self.viewModel.start()

                    // After start, which reopens the last project, so a file double-clicked to launch Adept wins.
                    self.appDelegate.opening = { [viewModel = self.viewModel] url in
                        viewModel.document.dropped(url: url)
                    }
                }
        }
        .defaultSize(width: 1440, height: 900)
        .windowResizability(.contentMinSize)
        .commands {
            AdeptCommands(documentViewModel: self.viewModel.document, recordingViewModel: self.viewModel.recording,
                          takesViewModel: self.viewModel.takes, centerLayoutViewModel: self.viewModel.centerLayout,
                          welcomeViewModel: self.viewModel.welcome)
        }

        // Adept ▸ About Adept, which opens it; it isn't listed in the Window menu or reopened at launch.
        Window("About Adept", id: AboutView.windowID) {
            AboutView()
        }
        .windowResizability(.contentMinSize)
        .defaultPosition(.center)
        .restorationBehavior(.disabled)
        .commandsRemoved()

        // Adept ▸ Settings… (⌘,)
        Settings {
            SettingsView(viewModel: self.viewModel.settings)
        }
    }
}
