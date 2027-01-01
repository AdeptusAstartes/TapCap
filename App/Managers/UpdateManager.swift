//
//  UpdateManager.swift
//  TapCap
//
//  Created on 12/22/26.
//

import Sparkle

/// Finds and installs new versions of TapCap, with Sparkle, which also shows all the windows for it.
///
/// Sparkle reads where the updates are and the key they're signed with from Info.plist. It keeps the person's
/// choices itself, and asks at the second launch whether to check automatically.
///
/// It never installs an update without asking (`SUAllowsAutomaticUpdates` is off in Info.plist): people would miss
/// what's new.
@MainActor
final class UpdateManager {
    private let controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: nil, userDriverDelegate: nil)

    /// Whether this copy of TapCap updates itself: only a release does. One being worked on would be replaced
    /// by the last release.
    var isAvailable: Bool {
        #if DEBUG
        return false
        #else
        return true
        #endif
    }

    /// Whether TapCap looks for a new version on its own: each time it opens, and once a day while it stays open.
    var checksAutomatically: Bool {
        get {
            return self.controller.updater.automaticallyChecksForUpdates
        }

        set {
            self.controller.updater.automaticallyChecksForUpdates = newValue
        }
    }

    init() {
        if self.isAvailable {
            self.controller.startUpdater()

            // Sparkle only checks once a day, and a new version can come out right after that.
            if self.checksAutomatically {
                self.controller.updater.checkForUpdatesInBackground()
            }
        }
    }

    /// Looks for a new version now, and says so if there's none.
    func checkForUpdates() {
        self.controller.checkForUpdates(nil)
    }
}
