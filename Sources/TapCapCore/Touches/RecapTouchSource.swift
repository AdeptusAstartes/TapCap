//
//  RecapTouchSource.swift
//  TapCap
//
//  Created on 12/16/26.
//

import Foundation

/// Touches from the recap log ("message B", see `RecapLog`): every touch XCTest sends into an iOS
/// simulator, with its real path, from Maestro and XCUITest alike. The recap log has only the
/// first finger, so the other fingers of multi-finger gestures come from XCTest's gesture steps
/// ("message A", see `XCTestActionLog`), streamed with it. Touches made with the mouse in the
/// Simulator aren't in either. The log is streamed from just before recording starts.
public final class RecapTouchSource: TouchSource, @unchecked Sendable {

    /// A line of the stream: a recap event or a gesture step.
    enum Item: Sendable {
        case event(RecapEvent)
        case action(XCTestAction)
    }

    public let udid: String
    public let display: DeviceDisplay
    private let stream: LogStream<Item>

    public init(udid: String, display: DeviceDisplay) {
        self.udid = udid
        self.display = display
        self.stream = LogStream(udid: udid, predicate: RecapLog.streamPredicate) { line in
            if let event = RecapLog.event(line: line) {
                return .event(event)
            }

            return XCTestActionLog.action(line: line).map { action in
                return .action(action)
            }
        }
    }

    public func prepare() async throws {
        try await self.stream.start()
    }

    /// Feeds new events to a finger tracker as they arrive and reports the touches that changed.
    public func watch(recordingStart: Date, scale: Double, touch: @escaping @Sendable (Int, Touch) -> Void) async {
        let tracker = FingerTracker(recordingStart: recordingStart, scale: scale)
        var read = 0
        var actions: [XCTestAction] = []
        var extraRead = 0

        while !Task.isCancelled {
            try? await Task.sleep(for: Self.watchInterval)
            let items = self.stream.items(after: read)

            // Most checks find nothing new.
            if items.isEmpty {
                continue
            }

            read += items.count
            var events: [RecapEvent] = []

            for item in items {
                switch item {
                case .event(let event):
                    events.append(event)

                case .action(let action):
                    actions.append(action)
                }
            }

            // Other fingers' samples are made whole gestures at a time, as their steps arrive.
            let extra = XCTestActionLog.extraFingerSamples(actions: actions, scale: scale)
            let newExtra = extra.dropFirst(extraRead)
            extraRead = extra.count

            let samples = events.map { event in
                return self.sample(event: event)
            } + newExtra
            var changed: [Int: Touch] = [:]

            for sample in samples where sample.time >= recordingStart {
                if let (id, found) = tracker.add(sample: sample) {
                    changed[id] = found
                }
            }

            for (id, found) in changed.sorted(by: { first, second in
                return first.key < second.key
            }) {
                touch(id, found)
            }
        }
    }

    public func finish(recordingStart: Date, duration: Double, scale: Double) async -> TouchReading {
        await self.stream.finish()

        var events: [RecapEvent] = []
        var actions: [XCTestAction] = []

        for item in self.stream.items(after: 0) {
            switch item {
            case .event(let event):
                events.append(event)

            case .action(let action):
                actions.append(action)
            }
        }

        let samples = events.map { event in
            return self.sample(event: event)
        } + XCTestActionLog.extraFingerSamples(actions: actions, scale: scale)

        return TouchReading(touches: FingerTracker.touches(samples: samples, recordingStart: recordingStart, duration: duration, scale: scale))
    }

    public func stop() {
        self.stream.stop()
    }

    private func sample(event: RecapEvent) -> FingerSample {
        let point = VideoPoint(x: event.x * self.display.width, y: event.y * self.display.height)
        return FingerSample(time: event.time, finger: 1, down: event.touching, point: point)
    }
}
