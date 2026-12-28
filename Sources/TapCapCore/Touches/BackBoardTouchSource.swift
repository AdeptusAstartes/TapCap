//
//  BackBoardTouchSource.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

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

            try? await Task.sleep(for: Self.watchInterval)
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
