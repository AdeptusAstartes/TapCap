//
//  WelcomeViewModel.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import Foundation

/// The welcome sheet: shown once, at the first launch, and again from Help ▸ Welcome to TapCap. It checks
/// what this Mac has of what TapCap works with. Nothing stops the app from opening: each tool is only
/// needed for some takes, and the command only for Terminal.
@MainActor
@Observable
final class WelcomeViewModel {

    enum ViewState: Equatable {
        case checking
        case checked(Checks)
    }

    /// What was found.
    struct Checks: Equatable {

        /// The Xcode version, or nil without Xcode.
        var xcode: String?

        /// Whether Maestro is installed, and its version when it could be read.
        var hasMaestro: Bool
        var maestroVersion: String?

        var hasAndroidSDK: Bool
        var commandLineTool: CommandLineToolStatus
    }

    private static let shownKey = "hasShownWelcome"

    var isShown = false
    private(set) var viewState: ViewState = .checking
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
        self.isShown = true

        Task {
            await self.check()
        }
    }

    func dismiss() {
        self.isShown = false
    }

    /// The app came to the front: something may have been installed meanwhile.
    func becameActive() {
        if !self.isShown || self.isInstalling {
            return
        }

        Task {
            await self.check()
        }
    }

    func installCommandLineTool() async {
        if let error = await self.install() {
            self.errorMessage = error
        }

        await self.check()
    }

    /// TapCap ▸ Install Command Line Tool…: installs it, or says why it can't, then says how it went.
    func installCommandLineToolFromMenu() async {
        switch self.commandLineTools.status() {
        case .notInApplications:
            self.menuInstallMessage = "To install the tapcap command, move TapCap to your Applications folder first."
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

        if self.isShown {
            await self.check()
        }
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

    private func check() async {
        // Maestro runs on Java and takes a second or two to say its version; the rest is quick.
        let hasMaestro = Maestro.isInstalled
        let maestroVersion = hasMaestro ? try? await Maestro.version() : nil
        let checks = Checks(xcode: await TapCapVersion.installedXcode(), hasMaestro: hasMaestro, maestroVersion: maestroVersion,
                            hasAndroidSDK: AndroidSDK.isInstalled, commandLineTool: self.commandLineTools.status())
        self.viewState = .checked(checks)
    }
}
