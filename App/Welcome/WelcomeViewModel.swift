//
//  WelcomeViewModel.swift
//  TapCap
//
//  Created on 12/20/26.
//

import Foundation

/// The welcome sheet: shown once, at the first launch, and again from Help ▸ Welcome to TapCap. It says what TapCap
/// does and offers the `tapcap` command. It checks for nothing else: whatever a project needs (Maestro, say) is
/// checked when that project is open, where it matters.
@MainActor
@Observable
final class WelcomeViewModel {
    private static let shownKey = "hasShownWelcome"

    var isShown = false

    /// Whether the `tapcap` command is installed, and if not, whether it can be.
    private(set) var commandLineTool: CommandLineToolStatus = .notInstalled
    private(set) var isInstalling = false
    var errorMessage: String?

    /// How installing from the menu went, for an alert over the window (the sheet shows it in its row).
    var menuInstallMessage: String?

    private let commandLineTools = CommandLineToolManager()

    /// Shows the sheet if it has never been shown on this Mac.
    func showIfFirstLaunch() {
        if UserDefaults.standard.bool(forKey: Self.shownKey) {
            return
        }

        UserDefaults.standard.set(true, forKey: Self.shownKey)
        self.show()
    }

    func show() {
        self.commandLineTool = self.commandLineTools.status()
        self.isShown = true
    }

    func dismiss() {
        self.isShown = false
    }

    /// The app came to the front: the command may have been installed or removed meanwhile.
    func becameActive() {
        if self.isShown && !self.isInstalling {
            self.commandLineTool = self.commandLineTools.status()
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
            self.menuInstallMessage = "To install the tapcap command, copy TapCap to your Applications folder first."
            return

        case .blocked:
            self.menuInstallMessage = "Something else is already at /usr/local/bin/tapcap. Remove it, then install again."
            return

        case .installed, .notInstalled, .elsewhere:
            break
        }

        if let error = await self.install() {
            self.menuInstallMessage = error
        } else if self.commandLineTools.status() == .installed {
            self.menuInstallMessage = "The tapcap command is installed. Type tapcap --help in Terminal."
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
