//
//  CenterLayoutViewModel.swift
//  TapCap
//
//  Created on 12/16/26.
//

import Foundation

/// How the window is laid out: the Live Simulator and the player side by side or stacked, whether the
/// player and the output are showing, and whether the style panel is. Remembered between launches.
@MainActor
@Observable
final class CenterLayoutViewModel {
    private static let stackedKey = "centerLayoutStacked"
    private static let playerShownKey = "centerLayoutPlayerShown"
    private static let outputShownKey = "centerLayoutMaestroOutputShown"
    private static let stylePanelShownKey = "stylePanelShown"
    private static let outputHeightKey = "outputHeight"

    /// How tall the output drawer can be made.
    static let outputHeights: ClosedRange<Double> = 100...600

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

    /// Whether the output drawer is open, under the panes. Closed by default.
    private(set) var isOutputShown: Bool {
        didSet {
            UserDefaults.standard.set(self.isOutputShown, forKey: Self.outputShownKey)
        }
    }

    /// Whether the style panel is showing, at the window's right. Settable, because the panel is an
    /// inspector, which SwiftUI shows and hides through a binding.
    var isStylePanelShown: Bool {
        didSet {
            UserDefaults.standard.set(self.isStylePanelShown, forKey: Self.stylePanelShownKey)
        }
    }

    /// The output drawer's height, dragged from its top edge, kept between launches.
    private(set) var outputHeight: Double {
        didSet {
            UserDefaults.standard.set(self.outputHeight, forKey: Self.outputHeightKey)
        }
    }

    /// Counts View ▸ Split Panes Evenly (and double-clicks on the divider): each one splits the panes in half.
    private(set) var evenSplits = 0

    init() {
        let defaults = UserDefaults.standard
        self.isStacked = defaults.bool(forKey: Self.stackedKey)
        self.isPlayerShown = defaults.object(forKey: Self.playerShownKey) as? Bool ?? true
        self.isOutputShown = defaults.bool(forKey: Self.outputShownKey)
        self.isStylePanelShown = defaults.object(forKey: Self.stylePanelShownKey) as? Bool ?? true
        self.outputHeight = defaults.object(forKey: Self.outputHeightKey) as? Double ?? 200
    }

    func toggleStylePanel() {
        self.isStylePanelShown.toggle()
    }

    func toggleOutput() {
        self.isOutputShown.toggle()
    }

    func toggleStacked() {
        self.isStacked.toggle()
    }

    func togglePlayer() {
        self.isPlayerShown.toggle()
    }

    /// Sets the drawer's height, kept within `outputHeights`.
    func resizeOutput(to height: Double) {
        self.outputHeight = min(max(height, Self.outputHeights.lowerBound), Self.outputHeights.upperBound)
    }

    func splitEvenly() {
        self.evenSplits += 1
    }

    /// Something was picked to play, so the player has to be showing.
    func showPlayer() {
        self.isPlayerShown = true
    }
}
