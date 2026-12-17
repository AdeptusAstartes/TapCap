//
//  BackBoardLog.swift
//  Adept
//
//  Created on 12/16/26.
//

import Foundation

/// Reads the touches iOS itself handles: `backboardd`, the simulated iOS's touch system, logs
/// every touch at Debug level (subsystem `com.apple.BackBoard`, category `TouchEvents`), whether
/// it came from a mouse in the Simulator or from a test. Each touch is logged once for the screen,
/// in screen pixels, and again for each window it goes to, in that window's points; only the
/// screen's line is read (the one naming neither `sgp` nor a `behavior`):
///
///     Digitizer token: 0x73EA1E8D; down; subevents: [
///         path: 2; {670, 1586}; down; touchID: 0x6B; {670, 1586},
///         path: 3; {650, 1577}; down; touchID: 0x6C; {650, 1577}
///     ]
///
/// Each finger is a `path`. Mouse touches on iOS 27.2 put ":: VendorDefined page:FF00 usage:102,"
/// before the first path; iOS 26.5 logged "[path: 2; {603, 870}; down …]". Both are read.
///
/// This log's wording isn't an API. Everything that depends on it lives here, with tests built
/// from real lines (Xcode 27.2, iOS 27.2).
public enum BackBoardLog {

    /// `log stream` predicate for just these lines.
    static let predicate = "subsystem == \"com.apple.BackBoard\" AND category == \"TouchEvents\" AND eventMessage BEGINSWITH \"Digitizer token\""

    /// The finger samples in one line of `log stream --style ndjson`: none if it isn't the
    /// screen's line for a touch.
    public static func samples(line: String) -> [FingerSample] {
        guard line.hasPrefix("{"),
              let object = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
              let message = object["eventMessage"] as? String,
              let timestamp = object["timestamp"] as? String,
              let time = RecapLog.date(timestamp: timestamp) else {
            return []
        }

        return Self.samples(message: message, time: time)
    }

    static func samples(message: String, time: Date) -> [FingerSample] {
        guard message.hasPrefix("Digitizer token"), let subevents = message.range(of: "subevents:") else {
            return []
        }

        // Windows' lines name "sgp" or a "behavior" before their subevents.
        let header = message[..<subevents.lowerBound]

        if header.contains("sgp") || header.contains("behavior") {
            return []
        }

        var samples: [FingerSample] = []

        // "path: 2; {670, 1586}; down; touchID: 0x6B; {670, 1586}"
        for part in message[subevents.upperBound...].components(separatedBy: "path:").dropFirst() {
            let fields = part.split(separator: ";").map { field in
                return field.trimmingCharacters(in: .whitespacesAndNewlines)
            }

            guard fields.count >= 3,
                  let finger = Int(fields[0]),
                  let point = Self.point(text: fields[1]) else {
                continue
            }

            let phase = fields[2]

            guard ["down", "move", "up", "cancel"].contains(phase) else {
                continue
            }

            samples.append(FingerSample(time: time, finger: finger, down: phase == "down" || phase == "move", point: point))
        }

        return samples
    }

    /// "{670, 1586}"
    private static func point(text: String) -> VideoPoint? {
        guard text.hasPrefix("{"), text.hasSuffix("}") else {
            return nil
        }

        let numbers = text.dropFirst().dropLast().split(separator: ",").compactMap { part in
            return Double(part.trimmingCharacters(in: .whitespaces))
        }

        guard numbers.count == 2 else {
            return nil
        }

        return VideoPoint(x: numbers[0], y: numbers[1])
    }
}

/// Touches made by hand in the Simulator, from backboardd (see `BackBoardLog`), every finger.
/// It sees tests' touches too, so it's only used when nothing else is touching the screen.
public final class BackBoardTouchSource: TouchSource, @unchecked Sendable {
    public let udid: String
    private let stream: LogStream<[FingerSample]>

    public init(udid: String) {
        self.udid = udid
        self.stream = LogStream(udid: udid, predicate: BackBoardLog.predicate) { line in
            let samples = BackBoardLog.samples(line: line)
            return samples.isEmpty ? nil : samples
        }
    }

    public func prepare() async throws {
        try await self.stream.start()
    }

    public func watch(recordingStart: Date, scale: Double, touch: @escaping @Sendable (Int, Touch) -> Void) async {
        let tracker = FingerTracker(recordingStart: recordingStart, scale: scale)
        var read = 0

        while !Task.isCancelled {
            let batches = self.stream.items(after: read)
            read += batches.count
            var changed: [Int: Touch] = [:]

            for sample in batches.joined() where sample.time >= recordingStart {
                if let (id, found) = tracker.add(sample: sample) {
                    changed[id] = found
                }
            }

            for (id, found) in changed.sorted(by: { first, second in
                return first.key < second.key
            }) {
                touch(id, found)
            }

            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    public func finish(recordingStart: Date, duration: Double, scale: Double) async -> TouchReading {
        await self.stream.finish()
        let samples = Array(self.stream.items(after: 0).joined())
        return TouchReading(touches: FingerTracker.touches(samples: samples, recordingStart: recordingStart, duration: duration, scale: scale))
    }

    public func stop() {
        self.stream.stop()
    }
}
