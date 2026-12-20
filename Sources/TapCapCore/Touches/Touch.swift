//
//  Touch.swift
//  TapCap
//
//  Created on 12/15/26.
//

import Foundation

/// A position in the video, in pixels, with the origin at the top left.
public struct VideoPoint: Hashable, Codable, Sendable {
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
    ///   - screen: the screen's size in video pixels, portrait, to place swipes made in landscape;
    ///     without it they're left as logged.
    public static func touches(from events: [DriverLogEvent], recordingStart: Date, duration: Double, scale: Double, screen: CGSize?) -> [Touch] {
        var touches: [Touch] = []
        var orientation = ScreenOrientation.portrait

        for event in events {

            // Before the check below: the simulator may have been turned before recording began.
            if case .orientation(let turned) = event.kind {
                orientation = turned
                continue
            }

            let start = event.time.timeIntervalSince(recordingStart)

            if start < 0 || start > duration {
                continue
            }

            switch event.kind {
            case .tap(let point):
                let pixel = VideoPoint(x: point.x * scale, y: point.y * scale)
                touches.append(Touch(kind: .tap, start: start, from: pixel, to: pixel, move: 0))

            case .swipe(let from, let to, let duration):
                touches.append(Touch(kind: .swipe, start: start,
                                     from: Self.portrait(point: from, orientation: orientation, scale: scale, screen: screen),
                                     to: Self.portrait(point: to, orientation: orientation, scale: scale, screen: screen), move: duration))

            case .longPress(let point, let duration):
                let pixel = VideoPoint(x: point.x * scale, y: point.y * scale)
                touches.append(Touch(kind: .longPress, start: start, from: pixel, to: pixel, move: duration))

            // Typing has no position: Maestro sends characters without tapping keys.
            case .textInput, .orientation:
                break
            }
        }

        return touches
    }

    /// A point on the screen as it's turned, in video pixels. Recordings are stored in portrait
    /// however the simulator is turned (see `VideoInfo.transform`).
    private static func portrait(point: ScreenPoint, orientation: ScreenOrientation, scale: Double, screen: CGSize?) -> VideoPoint {
        let x = point.x * scale
        let y = point.y * scale

        guard let screen else {
            return VideoPoint(x: x, y: y)
        }

        switch orientation {
        case .landscapeLeft:
            return VideoPoint(x: screen.width - y, y: x)

        case .landscapeRight:
            return VideoPoint(x: y, y: screen.height - x)

        // Upside down, the points haven't been seen in a real log, so they're left as they are.
        case .portrait, .upsideDown:
            return VideoPoint(x: x, y: y)
        }
    }
}
