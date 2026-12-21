//
//  DevicesViewModel.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import Foundation

/// The simulators and emulators running, and the one chosen: takes record it, and the Live Simulator
/// shows it. Only devices the open flow or test can run on are offered.
@MainActor
@Observable
final class DevicesViewModel {

    /// What the open file can run on.
    private(set) var platforms = DevicePlatform.allCases

    /// The chosen device, by its ID.
    var selectedID: String? {
        didSet {
            if self.selectedID != oldValue {
                self.selectionChanged?(self.selected)
            }
        }
    }

    /// Called when another device is chosen.
    @ObservationIgnored var selectionChanged: (((any Device)?) -> Void)?

    private var running: [any Device] = []
    private let deviceManager = DeviceManager()

    /// The devices to choose from.
    var devices: [any Device] {
        return self.running.filter { device in
            return self.platforms.contains(device.platform)
        }
    }

    /// The chosen device, if it's still running.
    var selected: (any Device)? {
        return self.devices.first { device in
            return device.id == self.selectedID
        }
    }

    /// What the chosen device is, for the center's switcher and header: "Simulator" or "Emulator", or "Device"
    /// with none chosen.
    var selectedKind: String {
        switch self.selected?.platform {
        case .iOS:
            return "Simulator"

        case .android:
            return "Emulator"

        case nil:
            return "Device"
        }
    }

    /// What the chosen device is, in a sentence: "iOS simulator", "Android emulator", or "device" with none.
    var selectedDeviceKind: String {
        return self.selected?.platform.deviceKind ?? "device"
    }

    /// The chosen device's symbol: an iPhone for a simulator, a plain phone otherwise.
    var selectedSymbol: String {
        if self.selected?.platform == .iOS {
            return "iphone"
        }

        return "smartphone"
    }

    /// The simulator to build UI tests for, to list them: the chosen one, or any while an emulator
    /// is chosen.
    var testSimulator: (any Device)? {
        if let selected = self.selected, selected.platform == .iOS {
            return selected
        }

        return self.running.first { device in
            return device.platform == .iOS
        }
    }

    /// Looks for running devices again.
    func refresh() async {
        self.running = (try? await self.deviceManager.runningDevices()) ?? []
        self.chooseIfNeeded()
    }

    /// Offers only devices of these platforms.
    func offer(platforms: [DevicePlatform]) {
        self.platforms = platforms
        self.chooseIfNeeded()
    }

    /// If the chosen device has shut down, or can't run what's open, the first that can is chosen.
    private func chooseIfNeeded() {
        if self.selected == nil {
            self.selectedID = self.devices.first?.id
        }
    }
}
