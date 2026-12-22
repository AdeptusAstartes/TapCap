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

    /// The platform the next take is recorded on: the chosen device's, or the only one there is. Nil if it could be
    /// either.
    var takePlatform: DevicePlatform? {
        if let selected = self.selected {
            return selected.platform
        }

        return self.platforms.count == 1 ? self.platforms.first : nil
    }

    /// What the chosen device is, for the center's switcher: "Simulator" or "Emulator", or "Device" with none
    /// chosen.
    var selectedKind: LocalizedStringResource {
        switch self.selected?.platform {
        case .iOS:
            return .deviceSimulator

        case .android:
            return .deviceEmulator

        case nil:
            return .centerDevice
        }
    }

    /// What the live view shows and how to use it, for its tooltip.
    var liveViewExplanation: LocalizedStringResource {
        switch self.selected?.platform {
        case .iOS:
            return .centerDeviceHelpIOS

        case .android:
            return .centerDeviceHelpAndroid

        case nil:
            return .centerDeviceHelpNone
        }
    }

    /// What the device menu says when it's empty: which kinds of device aren't running.
    var noneRunningText: LocalizedStringResource {
        switch self.platforms {
        case [.iOS]:
            return .deviceNoneRunningIOS

        case [.android]:
            return .deviceNoneRunningAndroid

        default:
            return .deviceNoneRunningAny
        }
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
