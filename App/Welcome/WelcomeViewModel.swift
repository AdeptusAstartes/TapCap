//
//  WelcomeViewModel.swift
//  TapCap
//
//  Created on 12/20/26.
//

import Foundation

/// The welcome sheet: shown at every launch until Get Started is clicked, and from Help ▸ Welcome to TapCap. It says
/// what TapCap does, and offers the `tapcap` command, and TapCap for AI agents. It checks for nothing else: whatever a project needs (Maestro, say) is
/// checked when that project is open, where it matters.
@MainActor
@Observable
final class WelcomeViewModel {
    /// Set once Get Started has been clicked.
    private static let shownKey = "hasShownWelcome"

    var isShown = false

    /// Whether the `tapcap` command is installed, and if not, whether it can be.
    private(set) var commandLineTool: CommandLineToolStatus = .notInstalled
    private(set) var isInstalling = false
    var errorMessage: String?

    /// How installing from the menu went, for an alert over the window (the sheet shows it in its row).
    var menuInstallMessage: String?

    let aiApps = AIAppsViewModel()

    private let commandLineTools = CommandLineToolManager()

    /// At launch: shows the sheet unless Get Started has been clicked on this Mac.
    func showIfNeeded() {
        if UserDefaults.standard.bool(forKey: Self.shownKey) {
            return
        }

        self.show()
    }

    func show() {
        self.commandLineTool = self.commandLineTools.status()
        self.isShown = true
    }

    /// Get Started. Closing the sheet any other way (Escape, quitting) leaves it for the next launch.
    func getStarted() {
        UserDefaults.standard.set(true, forKey: Self.shownKey)
        self.isShown = false
    }

    /// The app came to the front: the command may have been installed or removed meanwhile.
    func becameActive() {
        if self.isShown && !self.isInstalling {
            self.commandLineTool = self.commandLineTools.status()

            Task {
                await self.aiApps.refresh()
            }
        }
    }

    func installCommandLineTool() async {
        if let error = await self.install() {
            self.errorMessage = error
        }

        self.commandLineTool = self.commandLineTools.status()
    }

    /// TapCap ▸ Install Command Line Tool…: installs it, or says why it can't, then says how it went.
    func installCommandLineToolFromMenu() async {
        switch self.commandLineTools.status() {
        case .cantInstallHere:
            self.menuInstallMessage = String(localized: .welcomeMenuCantInstallHere)
            return

        case .blocked:
            self.menuInstallMessage = String(localized: .welcomeMenuBlocked)
            return

        case .installed, .notInstalled, .elsewhere:
            break
        }

        if let error = await self.install() {
            self.menuInstallMessage = error
        } else if self.commandLineTools.status() == .installed {
            self.menuInstallMessage = String(localized: .welcomeMenuInstalled)
        }

        self.commandLineTool = self.commandLineTools.status()
    }

    /// Makes the link. Returns what went wrong, or nil, also when the person cancels the password prompt.
    private func install() async -> String? {
        self.isInstalling = true

        defer {
            self.isInstalling = false
        }

        do {
            try await self.commandLineTools.install()
            return nil
        } catch is CancellationError {
            return nil
        } catch {
            return String(describing: error)
        }
    }
}
