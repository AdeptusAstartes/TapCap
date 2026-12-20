//
//  XCTestActionLog.swift
//  TapCap
//
//  Created on 12/16/26.
//

import Foundation

/// One step of a planned XCTest gesture: where each finger is, some seconds into the gesture.
public struct XCTestAction: Sendable {

    /// When the step was logged. Every step of a gesture is logged together, as it starts.
    public var time: Date

    /// Seconds from the start of the gesture.
    public var offset: Double

    /// Fingers, by XCTest's number (1, 2, …), and their position in screen points, portrait.
    public var fingers: [Int: (x: Double, y: Double)]

    /// Fingers that lift at this step.
    public var lifting: Set<Int>
}

/// Reads "message A": XCTest's plan for each gesture it synthesizes (Maestro's iOS driver and
/// XCUITest), logged by the simulator's `testmanagerd` at Default level (subsystem
/// `com.apple.dt.xctest`, `Added action for event state %{public}@`). Each gesture's steps are
/// logged together as it starts, with every finger's position. Swipes aren't logged this way.
/// The recap log has every touch but only the first finger, so this gives the other fingers of
/// a pinch or a two-finger tap.
///
/// This log's wording isn't an API. Everything that depends on it lives here, with tests built
/// from real lines (Xcode 27.2, iOS 27.2).
public enum XCTestActionLog {

    /// `log stream` predicate for just these lines.
    static let predicate = "subsystem == \"com.apple.dt.xctest\" AND eventMessage BEGINSWITH \"Added action for event state\""

    /// Samples between keyframes, as often as the recap log has them.
    static let sampleInterval = 1.0 / 60

    /// How long after its steps are logged a gesture's first finger lands.
    static let loggedEarly = 0.005

    /// The step in one line of `log stream --style ndjson`, or nil if it isn't one.
    public static func action(line: String) -> XCTestAction? {
        guard line.hasPrefix("{"),
              let object = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
              let message = object["eventMessage"] as? String,
              let timestamp = object["timestamp"] as? String,
              let time = RecapLog.date(timestamp: timestamp) else {
            return nil
        }

        return Self.action(message: message, time: time)
    }

    /// The step in an `Added action for event state` message:
    ///
    ///     Added action for event state <_XCSynthesizedTouchEventState: 0x…> offset:0.100
    ///     update touch:{
    ///         1 = "<_XCSynthesizedPointerEvent: 0x…> {225, 483}";
    ///     }
    ///     lift touch:{
    ///         1 = "<_XCSynthesizedPointerEvent: 0x…> {225, 483}";
    ///     }
    static func action(message: String, time: Date) -> XCTestAction? {
        guard message.hasPrefix("Added action for event state"),
              let offsetRange = message.range(of: "offset:") else {
            return nil
        }

        let offsetText = message[offsetRange.upperBound...].prefix { character in
            return character.isNumber || character == "."
        }

        guard let offset = Double(offsetText) else {
            return nil
        }

        var fingers: [Int: (x: Double, y: Double)] = [:]
        var lifting: Set<Int> = []
        var phase = ""

        for line in message.split(separator: "\n").dropFirst() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.hasSuffix("touch:{") {
                phase = String(trimmed.prefix { character in
                    return character != " "
                })
                continue
            }

            // `1 = "<_XCSynthesizedPointerEvent: 0x…> {225, 483}";`
            guard let equals = trimmed.firstIndex(of: "="),
                  let finger = Int(trimmed[..<equals].trimmingCharacters(in: .whitespaces)),
                  let open = trimmed.lastIndex(of: "{"),
                  let close = trimmed.lastIndex(of: "}"),
                  open < close else {
                continue
            }

            let numbers = trimmed[trimmed.index(after: open)..<close].split(separator: ",").compactMap { part in
                return Double(part.trimmingCharacters(in: .whitespaces))
            }

            guard numbers.count == 2 else {
                continue
            }

            fingers[finger] = (numbers[0], numbers[1])

            if phase == "lift" {
                lifting.insert(finger)
            }
        }

        guard !fingers.isEmpty else {
            return nil
        }

        return XCTestAction(time: time, offset: offset, fingers: fingers, lifting: lifting)
    }

    /// Samples for every finger after the first in multi-finger gestures, moving in straight
    /// lines between steps as XCTest moves them. The first finger is left to the recap log.
    /// Gestures still being logged (no lift for every finger yet) are left out.
    ///
    /// - Parameters:
    ///   - actions: the steps, in the order logged.
    ///   - scale: video pixels per screen point.
    public static func extraFingerSamples(actions: [XCTestAction], scale: Double) -> [FingerSample] {
        var samples: [FingerSample] = []

        for gesture in Self.gestures(actions: actions) where Self.isComplete(gesture: gesture) {
            // The steps are logged about 5 ms before the first finger lands.
            let start = gesture[0].time.addingTimeInterval(Self.loggedEarly)

            let fingers = Set(gesture.flatMap { action in
                return action.fingers.keys
            }).filter { finger in
                return finger > 1
            }

            for finger in fingers.sorted() {
                let keyframes = gesture.compactMap { action -> (offset: Double, x: Double, y: Double, lifts: Bool)? in
                    guard let point = action.fingers[finger] else {
                        return nil
                    }

                    return (action.offset, point.x, point.y, action.lifting.contains(finger))
                }

                samples += Self.samples(keyframes: keyframes, finger: finger, start: start, scale: scale)
            }
        }

        return samples
    }

    /// Splits steps into gestures: each starts at offset 0.
    static func gestures(actions: [XCTestAction]) -> [[XCTestAction]] {
        var gestures: [[XCTestAction]] = []

        for action in actions {
            if action.offset == 0 || gestures.isEmpty {
                gestures.append([action])
            } else {
                gestures[gestures.count - 1].append(action)
            }
        }

        return gestures
    }

    /// Whether every finger in a gesture has lifted, so all its steps are in.
    private static func isComplete(gesture: [XCTestAction]) -> Bool {
        let fingers = Set(gesture.flatMap { action in
            return action.fingers.keys
        })
        let lifted = Set(gesture.flatMap { action in
            return action.lifting
        })

        return fingers == lifted
    }

    private static func samples(keyframes: [(offset: Double, x: Double, y: Double, lifts: Bool)], finger: Int, start: Date, scale: Double) -> [FingerSample] {
        guard let first = keyframes.first else {
            return []
        }

        var samples: [FingerSample] = []

        func add(offset: Double, x: Double, y: Double, down: Bool) {
            let point = VideoPoint(x: x * scale, y: y * scale)
            samples.append(FingerSample(time: start.addingTimeInterval(offset), finger: finger, down: down, point: point))
        }

        add(offset: first.offset, x: first.x, y: first.y, down: true)

        for (from, to) in zip(keyframes, keyframes.dropFirst()) {
            let length = to.offset - from.offset
            var offset = from.offset + Self.sampleInterval

            while offset < to.offset {
                let fraction = length > 0 ? (offset - from.offset) / length : 1
                add(offset: offset, x: from.x + (to.x - from.x) * fraction, y: from.y + (to.y - from.y) * fraction, down: true)
                offset += Self.sampleInterval
            }

            add(offset: to.offset, x: to.x, y: to.y, down: !to.lifts)

            if to.lifts {
                break
            }
        }

        return samples
    }
}
