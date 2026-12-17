//
//  RecapTouchSource.swift
//  Adept
//
//  Created on 12/16/26.
//

import Foundation

public enum RecapError: Error, CustomStringConvertible {
    case streamDidNotStart(String)

    public var description: String {
        switch self {
        case .streamDidNotStart(let output):
            return "The simulator's log stream didn't start: \(output)"
        }
    }
}

/// Touches from the recap log ("message B", see `RecapLog`): every touch XCTest sends into an iOS
/// simulator, with its real path, from Maestro and XCUITest alike. The recap log has only the
/// first finger, so the other fingers of multi-finger gestures come from XCTest's gesture steps
/// ("message A", see `XCTestActionLog`), streamed with it. Touches made with the mouse in the
/// Simulator aren't in either. The log is streamed from just before recording starts.
public final class RecapTouchSource: TouchSource, @unchecked Sendable {

    /// A new stream takes about 0.3 s to start receiving, after it says it's filtering.
    static let startDelay = 0.5

    /// Lines can arrive a little after the event; the stream runs this much longer after the test.
    static let endDelay = 0.3

    public let udid: String
    public let display: SimulatorDisplay
    private let process: StreamingProcess
    private let lock = NSLock()
    private var events: [RecapEvent] = []
    private var actions: [XCTestAction] = []
    private var output: [String] = []
    private var streaming = false

    public init(udid: String, display: SimulatorDisplay) {
        self.udid = udid
        self.display = display
        self.process = StreamingProcess(executable: "/usr/bin/xcrun", arguments: RecapLog.streamArguments(udid: udid))
    }

    public func prepare() async throws {
        try self.process.start { [weak self] line in
            self?.received(line: line)
        }

        // `log stream` first prints "Filtering the log data using …".
        for _ in 0..<200 {
            if self.isStreaming() {
                try await Task.sleep(for: .seconds(Self.startDelay))
                return
            }

            if !self.process.isRunning {
                break
            }

            try await Task.sleep(for: .milliseconds(25))
        }

        self.process.interrupt()
        throw RecapError.streamDidNotStart(self.receivedOutput())
    }

    /// Feeds new events to a finger tracker every 50 ms and reports the touches that changed.
    public func watch(recordingStart: Date, scale: Double, touch: @escaping @Sendable (Int, Touch) -> Void) async {
        let tracker = FingerTracker(recordingStart: recordingStart, scale: scale)
        var read = 0
        var extraRead = 0

        while !Task.isCancelled {
            let (events, actions) = self.received(after: read)
            read += events.count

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

            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    public func finish(recordingStart: Date, duration: Double, scale: Double) async -> TouchReading {
        try? await Task.sleep(for: .seconds(Self.endDelay))
        self.stop()
        _ = await self.process.wait()

        let (events, actions) = self.received(after: 0)
        let samples = events.map { event in
            return self.sample(event: event)
        } + XCTestActionLog.extraFingerSamples(actions: actions, scale: scale)
        let tracker = FingerTracker(recordingStart: recordingStart, scale: scale)

        for sample in samples.sorted(by: { first, second in
            return first.time < second.time
        }) where sample.time >= recordingStart {
            tracker.add(sample: sample)
        }

        let touches = tracker.touches().filter { touch in
            return touch.start <= duration
        }

        return TouchReading(touches: touches)
    }

    public func stop() {
        self.process.interrupt()
    }

    private func sample(event: RecapEvent) -> FingerSample {
        let point = VideoPoint(x: event.x * self.display.width, y: event.y * self.display.height)
        return FingerSample(time: event.time, finger: 1, down: event.touching, point: point)
    }

    private func received(line: String) {
        let event = RecapLog.event(line: line)
        let action = event == nil ? XCTestActionLog.action(line: line) : nil
        self.lock.lock()

        defer {
            self.lock.unlock()
        }

        if let event {
            self.events.append(event)
        } else if let action {
            self.actions.append(action)
        } else if line.hasPrefix("Filtering the log data") {
            self.streaming = true
        } else if self.output.count < 20 {
            self.output.append(line)
        }
    }

    private func isStreaming() -> Bool {
        self.lock.lock()

        defer {
            self.lock.unlock()
        }

        return self.streaming
    }

    /// The recap events after the first `count`, and every gesture step so far.
    private func received(after count: Int) -> ([RecapEvent], [XCTestAction]) {
        self.lock.lock()

        defer {
            self.lock.unlock()
        }

        return (Array(self.events.dropFirst(count)), self.actions)
    }

    private func receivedOutput() -> String {
        self.lock.lock()

        defer {
            self.lock.unlock()
        }

        return self.output.joined(separator: "\n")
    }
}
