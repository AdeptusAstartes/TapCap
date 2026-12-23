//
//  StatusBarManager.swift
//  TapCap
//
//  Created on 12/18/26.
//

import TapCapCore

/// Overrides the chosen device's status bar (a fixed time, full battery, and signal) for as long as the open
/// project asks for it, so the Live Simulator shows what a take will record. It puts back only what it
/// changed: when the box is unchecked, another device is chosen, the project is closed, or TapCap quits.
///
/// A take then finds the status bar already overridden and leaves it as it is (see
/// `Simulator.overrideStatusBar`), so the command doesn't undo it at the end. Not a singleton: `AppViewModel`
/// keeps the one there is.
@MainActor
final class StatusBarManager {

    /// The device whose status bar this overrode, to put back.
    private var overridden: (any Device)?

    /// The change before this one: changes are made one at a time and in order, since each waits on the
    /// device's own tool.
    private var previous: Task<Void, Never>?

    /// Overrides `device`'s status bar, or not, and puts back any other this overrode.
    func show(overridden: Bool, device: (any Device)?) async {
        let previous = self.previous
        let change = Task {
            await previous?.value
            await self.apply(device: overridden ? device : nil)
        }

        self.previous = change
        await change.value
    }

    /// Overrides the status bar again on the device this overrode. A take on an Android emulator ends demo mode
    /// when it's over (Android can't say it was on already), so the app puts it back after each take.
    func reapply() async {
        let previous = self.previous
        let change = Task {
            await previous?.value

            if let overridden = self.overridden {
                _ = try? await overridden.overrideStatusBar()
            }
        }

        self.previous = change
        await change.value
    }

    private func apply(device: (any Device)?) async {
        if let overridden = self.overridden, overridden.id != device?.id {
            await overridden.restoreStatusBar()
            self.overridden = nil
        }

        // A status bar someone overrode by hand isn't changed, so it's not this one's to put back either.
        if let device, self.overridden == nil, (try? await device.overrideStatusBar()) == true {
            self.overridden = device
        }
    }
}
