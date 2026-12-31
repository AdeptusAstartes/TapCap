//
//  Beat.swift
//  TapCap
//
//  Created on 12/30/26.
//

import Foundation

/// The beat a Maestro flow's touches are on, for a take's click track. Only the flow can say it has one, in the `env` at
/// its top, where its scripts can read the same values:
///
///     env:
///       BPM: "120"
///       TAP_EARLY: "0.15"
///       DRAG_EARLY: "0.25"
///       SWIPE_EARLY: "0.3"
///
/// The last three are how many seconds before its beat each kind of touch starts, since the screen moves a moment after
/// the finger does. Without them, touches start on the beat.
public struct Beat: Equatable, Codable, Sendable {

    /// Beats a minute.
    public var tempo: Double
    public var tapEarly: Double = 0

    /// For a drag that goes back a little before the finger lifts, so the screen stops in an exact place.
    public var dragEarly: Double = 0

    /// For any other swipe.
    public var swipeEarly: Double = 0

    /// Seconds from one beat to the next.
    var interval: Double {
        return 60 / self.tempo
    }

    /// The beat of a project's Maestro flow, or nil if the flow doesn't say it has one.
    public static func load(file: TapCapFile) -> Beat? {
        guard file.settings.runner == .maestro, !file.settings.flow.isEmpty,
              let text = try? String(contentsOf: file.flowURL, encoding: .utf8) else {
            return nil
        }

        return Self.read(flow: text)
    }

    /// Reads only plain numbers in the flow's `env`, so TapCap needs no YAML parser.
    static func read(flow: String) -> Beat? {
        var values: [String: Double] = [:]
        var hasStarted = false
        var inEnv = false

        for line in flow.split(whereSeparator: \.isNewline) {
            if line.hasPrefix("---") {

                // A file may open with one, before its configuration.
                if hasStarted {
                    break
                }

                continue
            }

            if line.trimmingCharacters(in: .whitespaces).hasPrefix("#") {
                continue
            }

            hasStarted = true

            if line.first != " " && line.first != "\t" {
                inEnv = line.hasPrefix("env:")
            } else if inEnv, let match = line.wholeMatch(of: /\s+(\w+)\s*:\s*["']?([0-9.]+)["']?\s*(?:#.*)?/) {
                values[String(match.1)] = Double(match.2)
            }
        }

        guard let tempo = values["BPM"], tempo > 0 else {
            return nil
        }

        return Beat(tempo: tempo, tapEarly: values["TAP_EARLY"] ?? 0, dragEarly: values["DRAG_EARLY"] ?? 0, swipeEarly: values["SWIPE_EARLY"] ?? 0)
    }

    /// When the first beat is, in seconds into the video: the one the first touch is on. It's worked out from the second
    /// touch, a beat later, because a flow's first touch lands a little late. Nil without any touches.
    func first(touches: [Touch]) -> Double? {
        let touches = touches.sorted { first, second in
            return first.start < second.start
        }

        guard let first = touches.first else {
            return nil
        }

        guard touches.count > 1 else {
            return first.start + self.early(touch: first)
        }

        return touches[1].start + self.early(touch: touches[1]) - self.interval
    }

    private func early(touch: Touch) -> Double {
        switch touch.kind {
        case .tap, .longPress:
            return self.tapEarly

        case .swipe:
            return Self.goesBack(swipe: touch) ? self.dragEarly : self.swipeEarly
        }
    }

    /// Whether a swipe went farther than where it ended, as an exact drag does.
    private static func goesBack(swipe: Touch) -> Bool {
        let x = swipe.to.x - swipe.from.x
        let y = swipe.to.y - swipe.from.y
        let length = (x * x + y * y).squareRoot()

        return (swipe.path ?? []).contains { step in
            let distance = ((step.point.x - swipe.from.x) * x + (step.point.y - swipe.from.y) * y) / max(length, 1)
            return distance > length + 3
        }
    }
}
