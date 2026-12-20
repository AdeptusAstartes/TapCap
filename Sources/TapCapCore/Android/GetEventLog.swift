//
//  GetEventLog.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

/// Reads touches made by hand in the emulator from `adb shell getevent -lt`, which prints what
/// the emulated touchscreen sends Android. A test's touches never go through the touchscreen, so
/// they aren't here.
///
///     [   60068.719905] /dev/input/event1: EV_ABS       ABS_MT_TRACKING_ID   00000000
///     [   60068.719905] /dev/input/event1: EV_ABS       ABS_MT_POSITION_X    00001dff
///     [   60068.719905] /dev/input/event1: EV_ABS       ABS_MT_POSITION_Y    00001f5f
///     [   60068.719905] /dev/input/event1: EV_SYN       SYN_REPORT           00000000
///
/// Each finger has a slot, and only what changed is sent: lines are about the last slot named, a
/// tracking ID of `ffffffff` means the finger lifted, and `SYN_REPORT` ends a moment. A finger that
/// lands with the same X or Y as that slot's last one doesn't send it again. So a touch at the
/// very spot of one made before reading began can't be placed until it moves, and is left out.
///
/// Positions are fractions of the upright screen, however the screen is turned.
public struct GetEventLog {

    /// The largest position on either axis (the emulator's touchscreen; `getevent -lp` shows it).
    private static let maximum = 32767.0

    private struct Slot {
        var touching = false
        var changed = false
        var x: Double?
        var y: Double?
    }

    private let screen: CGSize
    private let bootedAt: Date
    private var slot = 0
    private var slots: [Int: Slot] = [:]

    /// - Parameters:
    ///   - screen: the upright screen's size, in pixels.
    ///   - bootedAt: when the emulator's uptime was 0, on the Mac's clock. Lines are timed by uptime.
    public init(screen: CGSize, bootedAt: Date) {
        self.screen = screen
        self.bootedAt = bootedAt
    }

    /// Adds a line, and returns the samples it completes: one for each finger that changed, when
    /// the line ends a moment.
    public mutating func samples(line: String) -> [FingerSample] {
        guard line.hasPrefix("["), let bracket = line.firstIndex(of: "]"),
              let uptime = Double(line[line.index(after: line.startIndex)..<bracket].trimmingCharacters(in: .whitespaces)) else {
            return []
        }

        // The device is left out when getevent was asked for only one, so count from the end.
        let words = line[line.index(after: bracket)...].split(whereSeparator: \.isWhitespace)

        guard words.count >= 3, let value = UInt32(words[words.count - 1], radix: 16) else {
            return []
        }

        switch words[words.count - 2] {
        case "ABS_MT_SLOT":
            self.slot = Int(value)

        case "ABS_MT_TRACKING_ID":
            self.change { slot in
                slot.touching = value != UInt32.max
            }

        case "ABS_MT_POSITION_X":
            let x = Double(value) / Self.maximum * self.screen.width
            self.change { slot in
                slot.x = x
            }

        case "ABS_MT_POSITION_Y":
            let y = Double(value) / Self.maximum * self.screen.height
            self.change { slot in
                slot.y = y
            }

        case "SYN_REPORT":
            return self.report(time: self.bootedAt.addingTimeInterval(uptime))

        default:
            break
        }

        return []
    }

    private mutating func change(edit: (inout Slot) -> Void) {
        edit(&self.slots[self.slot, default: Slot()])
        self.slots[self.slot]?.changed = true
    }

    private mutating func report(time: Date) -> [FingerSample] {
        var samples: [FingerSample] = []

        for (finger, slot) in self.slots.sorted(by: { first, second in
            return first.key < second.key
        }) where slot.changed {
            self.slots[finger]?.changed = false

            if let x = slot.x, let y = slot.y {
                samples.append(FingerSample(time: time, finger: finger, down: slot.touching, point: VideoPoint(x: x, y: y)))
            }
        }

        return samples
    }
}
