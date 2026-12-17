//
//  DevicesViewModel.swift
//  Adept
//
//  Created on 12/17/26.
//

import AdeptCore
import Foundation

/// The booted simulators, and the one chosen: takes record it, the Live Simulator shows it, and UI
/// tests are built for it.
@MainActor
@Observable
final class DevicesViewModel {
    private(set) var devices: [any Device] = []

    /// The chosen simulator, by its UDID.
    var selectedID: String? {
        didSet {
            if self.selectedID != oldValue {
                self.selectionChanged?(self.selectedID)
            }
        }
    }

    /// Called when another simulator is chosen.
    @ObservationIgnored var selectionChanged: ((String?) -> Void)?

    private let deviceManager = DeviceManager()

    /// The chosen simulator, if it's still booted.
    var selected: (any Device)? {
        return self.devices.first { device in
            return device.id == self.selectedID
        }
    }

    /// Looks for booted simulators again. If the chosen one has shut down, the first is chosen.
    func refresh() async {
        self.devices = (try? await self.deviceManager.runningDevices()) ?? []

        if self.selected == nil {
            self.selectedID = self.devices.first?.id
        }
    }
}
