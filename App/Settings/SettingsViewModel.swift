//
//  SettingsViewModel.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import AppKit

/// The app's own settings (TapCap ▸ Settings…), kept in the app's preferences. They change how
/// TapCap behaves on this Mac, not how touches are drawn, so they aren't in TapCap files.
@MainActor
@Observable
final class SettingsViewModel {

    /// How TapCap looks: as the Mac is set, or always light or dark.
    enum Appearance: String, CaseIterable {
        case system
        case light
        case dark

        var title: LocalizedStringResource {
            switch self {
            case .system:
                return .settingsAppearanceSystem

            case .light:
                return .settingsAppearanceLight

            case .dark:
                return .settingsAppearanceDark
            }
        }

        /// What the app is drawn in, or nil to follow the Mac.
        var nsAppearance: NSAppearance? {
            switch self {
            case .system:
                return nil

            case .light:
                return NSAppearance(named: .aqua)

            case .dark:
                return NSAppearance(named: .darkAqua)
            }
        }
    }

    /// The tabs in Settings, in order.
    enum Tab: CaseIterable {
        case general
        case liveView
        case recording
        case tools
        case aiApps

        var title: LocalizedStringResource {
            switch self {
            case .general:
                return .settingsGeneralTitle

            case .liveView:
                return .settingsLiveTitle

            case .recording:
                return .settingsRecordingTitle

            case .tools:
                return .settingsToolsTitle

            case .aiApps:
                return .settingsAiAppsTitle
            }
        }
    }

    /// The live view's delay can be set between these, in seconds. 0 shows the simulator as it
    /// is, with each touch drawn when it arrives (a little late), to compare.
    static let liveViewDelayRange = 0.0...3.0

    /// The delay on a fresh install: none. Touches reach TapCap within tens of milliseconds on a fast
    /// Mac (3–56 ms measured), too little to see; a delay is for Macs where they don't.
    static let defaultLiveViewDelay = 0.0

    private static let liveViewDelayKey = "liveViewDelay"
    private static let hidesSimulatorKey = "hidesSimulatorDuringAutomatedTakes"
    private static let appearanceKey = "appearance"

    /// The tab showing. Menu items open Settings at the one they're about.
    var tab = Tab.general

    let aiApps = AIAppsViewModel()
    let maestro = MaestroViewModel()
    let androidSDK = AndroidSDKViewModel()

    /// Light or dark, or as the Mac is set (the default). Set on the app itself, so every window follows it at
    /// once. SwiftUI's preferredColorScheme can force light or dark, but nil doesn't undo it: a window stays as
    /// it was forced instead of following the Mac again.
    var appearance: Appearance {
        didSet {
            UserDefaults.standard.set(self.appearance.rawValue, forKey: Self.appearanceKey)
            NSApplication.shared.appearance = self.appearance.nsAppearance
        }
    }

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

    /// Whether videos are rendered at 60 frames a second. Not in the preferences: `tapcap` has to see it too.
    var rendersAt60: Bool {
        didSet {
            TapCapState.remember(rendersAt60: self.rendersAt60)
        }
    }

    /// Whether what AI agents record is shown in TapCap. Not in the preferences: the MCP server has to see it too.
    var showsAgentTakes: Bool {
        didSet {
            TapCapState.remember(showsAgentTakes: self.showsAgentTakes)
        }
    }

    init() {
        let saved = UserDefaults.standard.object(forKey: Self.liveViewDelayKey) as? Double
        self.liveViewDelay = saved ?? Self.defaultLiveViewDelay
        let state = TapCapState.load()
        self.rendersAt60 = state.frameRate == 60
        self.showsAgentTakes = state.showsAgentTakes != false
        self.hidesSimulatorDuringAutomatedTakes = UserDefaults.standard.bool(forKey: Self.hidesSimulatorKey)
        self.appearance = Appearance(rawValue: UserDefaults.standard.string(forKey: Self.appearanceKey) ?? "") ?? .system
        NSApplication.shared.appearance = self.appearance.nsAppearance
    }
}
