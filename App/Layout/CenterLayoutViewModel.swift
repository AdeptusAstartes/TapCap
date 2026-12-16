//
//  CenterLayoutViewModel.swift
//  Adept
//
//  Created on 12/16/26.
//

import Foundation

/// How the center is laid out: the Live Simulator and the player side by side or stacked, and
/// whether the player is showing. Remembered between launches.
@MainActor
@Observable
final class CenterLayoutViewModel {
    private static let stackedKey = "centerLayoutStacked"
    private static let playerShownKey = "centerLayoutPlayerShown"
    private static let outputShownKey = "centerLayoutMaestroOutputShown"

    /// The player under the Live Simulator instead of beside it (suits landscape videos).
    private(set) var isStacked: Bool {
        didSet {
            UserDefaults.standard.set(self.isStacked, forKey: Self.stackedKey)
        }
    }

    /// Whether the player is showing; hidden, the Live Simulator gets the whole center.
    private(set) var isPlayerShown: Bool {
        didSet {
            UserDefaults.standard.set(self.isPlayerShown, forKey: Self.playerShownKey)
        }
    }

    /// Whether the Maestro output drawer is open, under the panes. Closed by default.
    private(set) var isOutputShown: Bool {
        didSet {
            UserDefaults.standard.set(self.isOutputShown, forKey: Self.outputShownKey)
        }
    }

    init() {
        let defaults = UserDefaults.standard
        self.isStacked = defaults.bool(forKey: Self.stackedKey)
        self.isPlayerShown = defaults.object(forKey: Self.playerShownKey) as? Bool ?? true
        self.isOutputShown = defaults.bool(forKey: Self.outputShownKey)
    }

    func toggleOutput() {
        self.isOutputShown.toggle()
    }

    func showOutput() {
        self.isOutputShown = true
    }

    func toggleStacked() {
        self.isStacked.toggle()
    }

    func togglePlayer() {
        self.isPlayerShown.toggle()
    }

    /// Something was picked to play, so the player has to be showing.
    func showPlayer() {
        self.isPlayerShown = true
    }
}
