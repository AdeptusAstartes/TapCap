//
//  UpdatesViewModel.swift
//  TapCap
//
//  Created on 12/22/26.
//

import Foundation

/// TapCap ▸ Check for Updates…, and the setting to check automatically.
@MainActor
@Observable
final class UpdatesViewModel {
    private let manager = UpdateManager()

    /// Whether this copy of TapCap can update itself. The menu item and the setting are off if not.
    var isAvailable: Bool {
        return self.manager.isAvailable
    }

    /// Sparkle keeps this, and can change it (when it asks at the second launch), so it's read from there each
    /// time rather than copied here.
    var checksAutomatically: Bool {
        get {
            self.access(keyPath: \.checksAutomatically)
            return self.manager.checksAutomatically
        }

        set {
            self.withMutation(keyPath: \.checksAutomatically) {
                self.manager.checksAutomatically = newValue
            }
        }
    }

    func checkForUpdates() {
        self.manager.checkForUpdates()
    }
}
