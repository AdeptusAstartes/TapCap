//
//  Touch.swift
//  Adept
//
//  Created on 12/15/26.
//

import Foundation

/// A position in the video, in pixels, with the origin at the top left.
public struct VideoPoint: Equatable, Codable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

/// A point on a drawn path, some seconds after the touch began.
public struct PathPoint: Equatable, Codable, Sendable {
    public var time: Double
    public var point: VideoPoint

    public init(time: Double, point: VideoPoint) {
        self.time = time
        self.point = point
    }
}

/// One touch to draw, placed in video time and pixels.
public struct Touch: Equatable, Codable, Sendable {

    public enum Kind: String, Codable, Sendable {
        case tap
        case longPress
        case swipe
    }

    public var kind: Kind

    /// Seconds into the video when the finger lands.
    public var start: Double

    public var from: VideoPoint
    public var to: VideoPoint

    /// Seconds the finger takes to travel from `from` to `to` for a swipe, or how long a long
    /// press is held. 0 for a tap.
    public var move: Double

    /// The path a swipe actually took, when it isn't a straight line (a mouse drag in the app's
    /// preview). Nil for Maestro's swipes, which are always straight from `from` to `to`.
    public var path: [PathPoint]?

    public init(kind: Kind, start: Double, from: VideoPoint, to: VideoPoint, move: Double) {
        self.kind = kind
        self.start = start
        self.from = from
        self.to = to
        self.move = move
    }

    /// Turns driver log events into touches for a recording.
    ///
    /// - Parameters:
    ///   - recordingStart: the wall-clock moment that is time 0 in the video.
    ///   - duration: the video's length; touches outside the recording are dropped.
    ///   - scale: video pixels per screen point (3 on an iPhone 18 Pro).
    public static func touches(from events: [DriverLogEvent], recordingStart: Date, duration: Double, scale: Double) -> [Touch] {
        var touches: [Touch] = []

        for event in events {
            let start = event.time.timeIntervalSince(recordingStart)

            if start < 0 || start > duration {
                continue
            }

            switch event.kind {
            case .tap(let point):
                let pixel = VideoPoint(x: point.x * scale, y: point.y * scale)
                touches.append(Touch(kind: .tap, start: start, from: pixel, to: pixel, move: 0))

            case .swipe(let from, let to, let duration):
                let fromPixel = VideoPoint(x: from.x * scale, y: from.y * scale)
                let toPixel = VideoPoint(x: to.x * scale, y: to.y * scale)
                touches.append(Touch(kind: .swipe, start: start, from: fromPixel, to: toPixel, move: duration))

            case .textInput:

                // Typing has no position in the log; see Experiment B in the plan.
                break
            }
        }

        return touches
    }
}
