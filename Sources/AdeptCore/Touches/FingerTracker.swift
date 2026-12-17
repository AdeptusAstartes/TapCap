//
//  FingerTracker.swift
//  Adept
//
//  Created on 12/16/26.
//

import Foundation

/// A finger's position at a moment, as a source that reports raw samples sees it (the recap
/// log's touch events, and later backboardd or Android's getevent).
public struct FingerSample: Equatable, Sendable {
    public var time: Date

    /// Which finger, for sources that tell fingers apart. Samples from the same finger number
    /// belong to one touch until it lifts.
    public var finger: Int

    /// False for the sample where the finger lifts.
    public var down: Bool

    /// In video pixels.
    public var point: VideoPoint

    public init(time: Date, finger: Int, down: Bool, point: VideoPoint) {
        self.time = time
        self.finger = finger
        self.down = down
        self.point = point
    }
}

/// Turns finger samples into touches as they arrive. Each touch keeps the ID it got when its
/// finger landed, and is updated with every sample until the finger lifts, so the live view can
/// draw a long swipe while it's still happening.
public final class FingerTracker {

    /// A finger that moves less than this many screen points stays a tap or a long press.
    static let swipeDistance = 10.0

    /// A finger held at least this long without moving is a long press; shorter, a tap.
    static let longPressTime = 0.4

    private let recordingStart: Date
    private let scale: Double
    private var nextID = 0

    // Fingers that are down: their touch's ID and samples so far.
    private var current: [Int: (id: Int, samples: [FingerSample])] = [:]
    private var finished: [(id: Int, samples: [FingerSample])] = []

    /// - Parameters:
    ///   - recordingStart: the wall-clock moment that is time 0 in the video.
    ///   - scale: video pixels per screen point, to judge movement in points.
    public init(recordingStart: Date, scale: Double) {
        self.recordingStart = recordingStart
        self.scale = scale
    }

    /// Adds a sample and returns its touch as it stands now, with its ID. Nil for a lift with
    /// no finger down (the take started mid-touch).
    @discardableResult
    public func add(sample: FingerSample) -> (id: Int, touch: Touch)? {
        var entry: (id: Int, samples: [FingerSample])

        if let existing = self.current[sample.finger] {
            entry = existing
        } else {
            guard sample.down else {
                return nil
            }

            entry = (self.nextID, [])
            self.nextID += 1
        }

        entry.samples.append(sample)

        if sample.down {
            self.current[sample.finger] = entry
        } else {
            self.current[sample.finger] = nil
            self.finished.append(entry)
        }

        return (entry.id, self.touch(samples: entry.samples))
    }

    /// Every touch so far, finished or not, in the order they began.
    public func touches() -> [Touch] {
        let all = self.finished + Array(self.current.values)

        return all.sorted { first, second in
            return first.id < second.id
        }.map { entry in
            return self.touch(samples: entry.samples)
        }
    }

    /// The touches in a take's samples (in any order): those that begin during the recording.
    public static func touches(samples: [FingerSample], recordingStart: Date, duration: Double, scale: Double) -> [Touch] {
        let tracker = FingerTracker(recordingStart: recordingStart, scale: scale)

        for sample in samples.sorted(by: { first, second in
            return first.time < second.time
        }) where sample.time >= recordingStart {
            tracker.add(sample: sample)
        }

        return tracker.touches().filter { touch in
            return touch.start <= duration
        }
    }

    private func touch(samples: [FingerSample]) -> Touch {
        let first = samples[0]
        let last = samples[samples.count - 1]
        let start = first.time.timeIntervalSince(self.recordingStart)
        let held = last.time.timeIntervalSince(first.time)

        let farthest = samples.map { sample in
            return hypot(sample.point.x - first.point.x, sample.point.y - first.point.y)
        }.max() ?? 0

        if farthest / self.scale >= Self.swipeDistance {
            var touch = Touch(kind: .swipe, start: start, from: first.point, to: last.point, move: held)
            touch.path = samples.map { sample in
                return PathPoint(time: sample.time.timeIntervalSince(first.time), point: sample.point)
            }
            return touch
        }

        if held >= Self.longPressTime {
            return Touch(kind: .longPress, start: start, from: first.point, to: first.point, move: held)
        }

        return Touch(kind: .tap, start: start, from: first.point, to: first.point, move: 0)
    }
}
