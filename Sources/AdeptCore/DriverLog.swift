//
//  DriverLog.swift
//  Adept
//
//  Created on 12/15/26.
//

import Foundation

/// A position on the simulator's screen, in points (the driver log's units), not video pixels.
public struct ScreenPoint: Equatable, Codable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

/// One thing Maestro's iOS driver did, read from its log.
public struct DriverLogEvent: Equatable, Sendable {

    public enum Kind: Equatable, Sendable {
        case tap(ScreenPoint)
        case swipe(from: ScreenPoint, to: ScreenPoint, duration: Double)

        // Maestro types through XCTest event synthesis, not by tapping keys, so typing has
        // text and a time but no position. The first character is sent alone, then the rest.
        // Deletes arrive as "\u{7F}".
        case textInput(String)
    }

    /// Wall-clock time of the log line.
    public var time: Date

    /// The driver runner's process ID, used to tell apart two simulators logging at once.
    public var processID: Int

    public var kind: Kind

    public init(time: Date, processID: Int, kind: Kind) {
        self.time = time
        self.processID = processID
        self.kind = kind
    }
}

/// Reads touch and typing events from Maestro's iOS driver log (`xctest_runner_*.log`).
///
/// This depends on Maestro's log wording, which isn't a stable API (tested with Maestro 2.14.0).
/// Everything that knows that wording is in this file.
public enum DriverLog {

    public static func events(at url: URL) throws -> [DriverLogEvent] {
        let data = try Data(contentsOf: url)
        return events(in: String(decoding: data, as: UTF8.self))
    }

    public static func events(in text: String) -> [DriverLogEvent] {

        // Timestamped lines look like:
        // 2026-12-14 12:20:13.386212-0500 maestro-driver-iosUITests-Runner[22308:2551187] Tapping 52.0, 822.0
        // The duplicate "    t =    18.42s Swipe (v2) ..." lines have no wall-clock time, so they never match.
        let linePattern = /^(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2})\.(\d+)([+-]\d{4}) \S+\[(\d+):\d+\] (.*)$/
        let tapPattern = /^Tapping (-?[\d.]+), (-?[\d.]+)$/
        let swipePattern = /^\[SwipeRouteHandlerV2\] Swipe \(v2\) from \((-?[\d.]+), (-?[\d.]+)\) to \((-?[\d.]+), (-?[\d.]+)\) with ([\d.]+) duration$/
        let textPattern = /^\[TextInputHelper\] (?:first character|remaining text): (.*)$/

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ssZ"

        var events: [DriverLogEvent] = []

        for line in text.split(whereSeparator: \.isNewline) {
            guard let parts = try? linePattern.wholeMatch(in: line) else {
                continue
            }

            let message = parts.5
            var kind: DriverLogEvent.Kind?

            if let tap = try? tapPattern.wholeMatch(in: message) {
                kind = point(x: tap.1, y: tap.2).map(DriverLogEvent.Kind.tap)
            } else if let swipe = try? swipePattern.wholeMatch(in: message) {
                if let from = point(x: swipe.1, y: swipe.2), let to = point(x: swipe.3, y: swipe.4), let duration = Double(swipe.5) {
                    kind = .swipe(from: from, to: to, duration: duration)
                }
            } else if let typed = try? textPattern.wholeMatch(in: message) {
                kind = .textInput(decodeText(text: typed.1))
            }

            guard let kind else {
                continue
            }

            // DateFormatter keeps only milliseconds, so the fraction (microseconds) is added separately.
            guard let wholeSeconds = formatter.date(from: "\(parts.1)\(parts.3)"),
                  let fraction = Double("0.\(parts.2)"),
                  let processID = Int(parts.4) else {
                continue
            }

            events.append(DriverLogEvent(time: wholeSeconds.addingTimeInterval(fraction), processID: processID, kind: kind))
        }

        return events
    }

    private static func point(x: Substring, y: Substring) -> ScreenPoint? {
        guard let x = Double(x), let y = Double(y) else {
            return nil
        }

        return ScreenPoint(x: x, y: y)
    }

    // The log escapes the delete character (0x7F) as "\^?".
    private static func decodeText(text: Substring) -> String {
        return String(text).replacing("\\^?", with: "\u{7F}")
    }
}
