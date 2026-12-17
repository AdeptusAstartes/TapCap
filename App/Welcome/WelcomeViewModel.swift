//
//  WelcomeViewModel.swift
//  Adept
//
//  Created on 12/17/26.
//

import AdeptCore
import Foundation

/// The welcome sheet: shown once, at the first launch, and again from Help ▸ Welcome to Adept. It checks
/// what this Mac has of what Adept works with. Nothing stops the app from opening: each tool is only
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
        self.isInstalling = true

        do {
            try await self.commandLineTools.install()
        } catch is CancellationError {
            // The person cancelled the password prompt: nothing to say.
        } catch {
            self.errorMessage = String(describing: error)
        }

        self.isInstalling = false
        await self.check()
    }

    private func check() async {
        // Maestro runs on Java and takes a second or two to say its version; the rest is quick.
        let hasMaestro = Maestro.isInstalled
        let maestroVersion = hasMaestro ? try? await Maestro.version() : nil
        let checks = Checks(xcode: await AdeptVersion.installedXcode(), hasMaestro: hasMaestro, maestroVersion: maestroVersion,
                            hasAndroidSDK: AndroidSDK.isInstalled, commandLineTool: self.commandLineTools.status())
        self.viewState = .checked(checks)
    }
}
