//
//  CenterLayoutViewModel.swift
//  TapCap
//
//  Created on 12/16/26.
//

import Foundation

/// How the window is laid out: what the center shows (`Mode`), whether the output drawer and the style panel
/// are showing, and how tall the drawer is. All but the mode are remembered between launches.
@MainActor
@Observable
final class CenterLayoutViewModel {

    /// What the center shows, one at a time, picked in the middle of the toolbar.
    enum Mode: Hashable, CaseIterable {
        // The device, live: what a take records.
        case device

        // The selected take's rendered video, exactly as it's saved.
        case rendered

        // The selected take's recording with its touches drawn live in the current style, to see a style
        // change on a real take before rendering it.
        case preview

        /// Its name, in the View menu and the center's switcher.
        var title: LocalizedStringResource {
            switch self {
            case .device:
                return .centerDevice

            case .rendered:
                return .centerRendered

            case .preview:
                return .centerPreview
            }
        }
    }

    private static let outputShownKey = "centerLayoutMaestroOutputShown"
    private static let stylePanelShownKey = "stylePanelShown"
    private static let outputHeightKey = "outputHeight"

    /// How tall the output drawer can be made.
    static let outputHeights: ClosedRange<Double> = 100...600

    /// What the center shows. Selecting a take shows it rendered, and a take starting shows the device.
    private(set) var mode = Mode.device

    /// Whether the output drawer is open, under the center. Closed by default.
    private(set) var isOutputShown: Bool {
        didSet {
            UserDefaults.standard.set(self.isOutputShown, forKey: Self.outputShownKey)
        }
    }

    /// Whether the style panel is showing, at the window's right.
    private(set) var isStylePanelShown: Bool {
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

    init() {
        let defaults = UserDefaults.standard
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

    func show(mode: Mode) {
        self.mode = mode
    }

    /// Sets the drawer's height, kept within `outputHeights`.
    func resizeOutput(to height: Double) {
        self.outputHeight = min(max(height, Self.outputHeights.lowerBound), Self.outputHeights.upperBound)
    }
}
