//
//  SettingsViewModel.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

/// The app's own settings (TapCap ▸ Settings…), kept in the app's preferences. They change how
/// the app behaves on this Mac, not how touches are drawn, so they aren't in TapCap files.
@MainActor
@Observable
final class SettingsViewModel {

    /// The live view's delay can be set between these, in seconds. 0 shows the simulator as it
    /// is, with each touch drawn when it arrives (a little late), to compare.
    static let liveViewDelayRange = 0.0...3.0

    /// The delay on a fresh install: none. Touches reach TapCap within tens of milliseconds on a fast
    /// Mac (3–56 ms measured), too little to see; a delay is for Macs where they don't.
    static let defaultLiveViewDelay = 0.0

    private static let liveViewDelayKey = "liveViewDelay"
    private static let hidesSimulatorKey = "hidesSimulatorDuringAutomatedTakes"

    /// How far behind the simulator the live view runs during a take, in seconds, so each touch
    /// has arrived by the time its moment is shown.
    var liveViewDelay: Double {
        didSet {
            UserDefaults.standard.set(self.liveViewDelay, forKey: Self.liveViewDelayKey)
        }
    }

    /// Whether the Simulator's app is hidden during automated takes (never manual ones, which need
    /// it).
    var hidesSimulatorDuringAutomatedTakes: Bool {
        didSet {
            UserDefaults.standard.set(self.hidesSimulatorDuringAutomatedTakes, forKey: Self.hidesSimulatorKey)
        }
    }

    init() {
        let saved = UserDefaults.standard.object(forKey: Self.liveViewDelayKey) as? Double
        self.liveViewDelay = saved ?? Self.defaultLiveViewDelay
        self.hidesSimulatorDuringAutomatedTakes = UserDefaults.standard.bool(forKey: Self.hidesSimulatorKey)
    }
}
