//
//  RecapLog.swift
//  Adept
//
//  Created on 12/16/26.
//

import Foundation

/// One touch event XCTest sent to the simulator, from the recap log.
public struct RecapEvent: Equatable, Sendable {
    public var time: Date

    /// Whether the finger is on the screen after this event.
    public var touching: Bool

    /// The position as fractions of the portrait screen, 0 to 1.
    public var x: Double
    public var y: Double
}

/// Reads "message B": the touch events XCTest's event synthesis sends into the simulator
/// (Maestro's iOS driver and XCUITest both use it). The simulator's `testmanagerd` logs each one
/// at Debug level (subsystem `com.apple.recap`, category `Playback`, `send event %{public}@`),
/// as a dump of the HID digitizer event, about every 16 ms while a finger is down. Debug lines
/// aren't kept, so they're streamed while the take runs.
///
/// This log's wording isn't an API. Everything that depends on it lives here, with tests built
/// from real lines (Xcode 27.2, iOS 27.2).
public enum RecapLog {

    /// `log stream` predicate for just these events.
    static let predicate = "subsystem == \"com.apple.recap\" AND category == \"Playback\" AND eventMessage BEGINSWITH \"send event\""

    /// The arguments to `xcrun` that stream these events, and XCTest's gesture steps (see
    /// `XCTestActionLog`), from a simulator, one JSON record a line.
    static func streamArguments(udid: String) -> [String] {
        let predicate = "(\(Self.predicate)) OR (\(XCTestActionLog.predicate))"
        return ["simctl", "spawn", udid, "log", "stream", "--level", "debug", "--style", "ndjson", "--predicate", predicate]
    }

    /// The touch event in one line of `log stream --style ndjson`, or nil if the line isn't a
    /// finger's touch event (stream notices, typing, other events).
    public static func event(line: String) -> RecapEvent? {
        guard line.hasPrefix("{"),
              let object = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
              let message = object["eventMessage"] as? String,
              let timestamp = object["timestamp"] as? String,
              let time = Self.date(timestamp: timestamp) else {
            return nil
        }

        return Self.event(message: message, time: time)
    }

    /// The touch event in a `send event` message.
    static func event(message: String, time: Date) -> RecapEvent? {
        guard message.hasPrefix("send event") else {
            return nil
        }

        // The event's own fields are the unindented "Name:   value" lines before ChildEvents
        // (other fingers, indented, and cut off when the message is truncated).
        var fields: [String: String] = [:]

        for line in message.split(separator: "\n").dropFirst() {
            if line.hasPrefix("ChildEvents:") {
                break
            }

            guard let first = line.first, !first.isWhitespace, let colon = line.firstIndex(of: ":") else {
                continue
            }

            let name = String(line[..<colon])
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            fields[name] = value
        }

        guard fields["EventType"] == "Digitizer",
              fields["TransducerType"] == "Finger",
              let touch = fields["Touch"],
              let x = fields["X"].flatMap(Double.init),
              let y = fields["Y"].flatMap(Double.init) else {
            return nil
        }

        return RecapEvent(time: time, touching: touch == "1", x: x, y: y)
    }

    /// The log's timestamp, "2026-12-16 19:36:10.110234-0500", to the microsecond.
    static func date(timestamp: String) -> Date? {
        // "2026-12-16 19:36:10" + ".110234" + "-0500"
        guard timestamp.count >= 25,
              let dot = timestamp.firstIndex(of: "."),
              let zone = timestamp[dot...].firstIndex(where: { character in
                  return character == "-" || character == "+"
              }) else {
            return nil
        }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ssZ"

        guard let whole = formatter.date(from: String(timestamp[..<dot]) + String(timestamp[zone...])),
              let fraction = Double("0" + timestamp[dot..<zone]) else {
            return nil
        }

        return whole.addingTimeInterval(fraction)
    }
}
