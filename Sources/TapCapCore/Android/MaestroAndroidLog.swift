//
//  MaestroAndroidLog.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

/// Reads the touches Maestro made on Android from its own log (`~/.maestro/tests/<date>/maestro.log`),
/// for emulators without Perfetto's touches (Google Play images).
///
/// Most touches are logged only in part, and Maestro's code fills in the rest:
///
/// - **Taps** log where (`Tapping at (640, 1476) using …`). Repeats and long presses log the
///   same single line; the command before it says which it is.
/// - **Swipes with a direction** log at most where they start (`Swiping UP from point: …`). They
///   end a tenth of the screen from the edge they go toward.
/// - **Other swipes** log nothing but their command.
///
/// Positions are on the screen as it's turned. Maestro logs when it turns the screen, but not when
/// the app does. A tap that Maestro retries because nothing changed (`retryTapIfNoChange`) is logged once.
///
/// The wording isn't an API, and how far swipes go isn't either (tested with Maestro 2.14.0).
/// Everything that knows them is in this file.
public struct MaestroAndroidLog {

    /// How long `longPressOn` holds. It's fixed in Maestro.
    private static let longPressTime = 3.0

    /// How long `scroll` takes. It's fixed in Maestro.
    private static let scrollTime = 0.4

    /// The least time between a repeated tap's touches: Maestro waits for each before the next.
    private static let tapTime = 0.17

    private enum Direction: String {
        case up = "UP"
        case down = "DOWN"
        case left = "LEFT"
        case right = "RIGHT"
    }

    /// What the command that's running says about the touches logged after it.
    private struct Command {
        var longPress = false
        var taps = 1
        var delay = 0.0
        var duration = MaestroAndroidLog.scrollTime
    }

    private let recordingStart: Date
    private let screen: CGSize
    private var rotation: ScreenRotation
    private var command = Command()

    // A command's details are logged again if it ends with a warning; only the first time counts.
    private var commandIsNew = false

    /// - Parameters:
    ///   - recordingStart: the wall-clock moment that is time 0 in the video.
    ///   - screen: the upright screen's size, in pixels.
    ///   - rotation: how the screen is turned when the log begins.
    public init(recordingStart: Date, screen: CGSize, rotation: ScreenRotation = .upright) {
        self.recordingStart = recordingStart
        self.screen = screen
        self.rotation = rotation
    }

    /// Adds a line, and returns the touches it's about, in the upright screen's pixels.
    public mutating func touches(line: String) -> [Touch] {

        // 12:21:07.016 [ INFO] maestro.Maestro.hierarchyBasedTap-ogj28Uc: Tapping at (640, 1476) using …
        guard let parts = line.wholeMatch(of: /(\d{2}):(\d{2}):(\d{2}\.\d{3}) \[ *[A-Z]+\] \S+: (.*)/),
              let time = self.date(hour: parts.1, minute: parts.2, second: parts.3) else {
            return []
        }

        let start = time.timeIntervalSince(self.recordingStart)
        let message = parts.4

        if message.hasSuffix(" RUNNING") {
            self.command = Command()
            self.commandIsNew = true
        } else if let details = message.range(of: " metadata CommandMetadata(") {
            guard self.commandIsNew else {
                return []
            }

            self.commandIsNew = false
            return self.touches(command: message[details.upperBound...], start: start)
        } else if let turned = message.wholeMatch(of: /Setting orientation: (\w+)/) {
            self.rotation = Self.rotation(name: turned.1) ?? self.rotation
        } else if let tap = message.prefixMatch(of: /Tapping at \((-?\d+), (-?\d+)\)/) {
            return self.taps(point: Self.point(x: tap.1, y: tap.2), start: start)
        } else if let swipe = message.wholeMatch(of: /Swiping (\w+) from point: Point\(x=(-?\d+), y=(-?\d+)\)/) {
            return self.swipe(direction: swipe.1, from: Self.point(x: swipe.2, y: swipe.3), start: start)
        } else if let swipe = message.wholeMatch(of: /Swiping (\w+) from center/) {
            return self.swipe(direction: swipe.1, from: self.point(x: 0.5, y: 0.5), start: start)
        } else if message == "Scrolling vertically" {
            return self.swipe(direction: "UP", from: self.point(x: 0.5, y: 0.5), start: start)
        }

        return []
    }

    /// Reads a command's details, and returns its touch if it's a swipe that logs nothing else.
    private mutating func touches(command: Substring, start: Double) -> [Touch] {
        self.command.longPress = command.contains("longPress=true")

        if let duration = command.firstMatch(of: /(?:scrollDuration|duration)=(\d+)/), let milliseconds = Double(duration.1) {
            self.command.duration = milliseconds / 1000
        }

        if let tapRepeat = command.firstMatch(of: /TapRepeat\(repeat=(\d+), delay=(\d+)\)/),
           let taps = Int(tapRepeat.1), let delay = Double(tapRepeat.2) {
            self.command.taps = taps
            self.command.delay = delay / 1000
        }

        guard command.contains("swipeCommand=SwipeCommand(") else {
            return []
        }

        if let swipe = command.firstMatch(of: /startPoint=Point\(x=(-?\d+), y=(-?\d+)\), endPoint=Point\(x=(-?\d+), y=(-?\d+)\)/) {
            return [self.swipe(from: Self.point(x: swipe.1, y: swipe.2), to: Self.point(x: swipe.3, y: swipe.4), start: start)]
        }

        if let swipe = command.firstMatch(of: /startRelative=([\d.]+)%, *([\d.]+)%, endRelative=([\d.]+)%, *([\d.]+)%/),
           let fromX = Float(swipe.1), let fromY = Float(swipe.2), let toX = Float(swipe.3), let toY = Float(swipe.4) {
            return [self.swipe(from: self.point(x: fromX / 100, y: fromY / 100), to: self.point(x: toX / 100, y: toY / 100), start: start)]
        }

        // With an element to start from, "Swiping … from point" follows.
        guard let swipe = command.firstMatch(of: /direction=(\w+), startPoint=null, endPoint=null, elementSelector=null/) else {
            return []
        }

        switch Direction(rawValue: String(swipe.1)) {
        case .up:
            return self.swipe(direction: swipe.1, from: self.point(x: 0.5, y: 0.5), start: start)

        case .down:
            return self.swipe(direction: swipe.1, from: self.point(x: 0.5, y: 0.2), start: start)

        case .left:
            return self.swipe(direction: swipe.1, from: self.point(x: 0.9, y: 0.5), start: start)

        case .right:
            return self.swipe(direction: swipe.1, from: self.point(x: 0.1, y: 0.5), start: start)

        case nil:
            return []
        }
    }

    private func taps(point: VideoPoint, start: Double) -> [Touch] {
        let upright = self.rotation.upright(point: point, screen: self.screen)

        return (0..<self.command.taps).map { index in
            let start = start + Double(index) * max(self.command.delay, Self.tapTime)

            if self.command.longPress {
                return Touch(kind: .longPress, start: start, from: upright, to: upright, move: Self.longPressTime)
            } else {
                return Touch(kind: .tap, start: start, from: upright, to: upright, move: 0)
            }
        }
    }

    /// A swipe toward an edge of the screen: it stops a tenth of the screen away from it.
    private func swipe(direction: Substring, from: VideoPoint, start: Double) -> [Touch] {
        var to = from

        switch Direction(rawValue: String(direction)) {
        case .up:
            to.y = self.point(x: 0, y: 0.1).y

        case .down:
            to.y = self.point(x: 0, y: 0.9).y

        case .left:
            to.x = self.point(x: 0.1, y: 0).x

        case .right:
            to.x = self.point(x: 0.9, y: 0).x

        case nil:
            return []
        }

        return [self.swipe(from: from, to: to, start: start)]
    }

    private func swipe(from: VideoPoint, to: VideoPoint, start: Double) -> Touch {
        return Touch(kind: .swipe, start: start,
                     from: self.rotation.upright(point: from, screen: self.screen),
                     to: self.rotation.upright(point: to, screen: self.screen), move: self.command.duration)
    }

    /// A point given as fractions of the screen as it's turned, cut to whole pixels as Maestro does.
    private func point(x: Float, y: Float) -> VideoPoint {
        let size = self.rotation.turned(screen: self.screen)
        return VideoPoint(x: Double((Float(size.width) * x).rounded(.down)), y: Double((Float(size.height) * y).rounded(.down)))
    }

    private static func point(x: Substring, y: Substring) -> VideoPoint {
        return VideoPoint(x: Double(x) ?? 0, y: Double(y) ?? 0)
    }

    private static func rotation(name: Substring) -> ScreenRotation? {
        switch name {
        case "PORTRAIT":
            return .upright

        case "LANDSCAPE_LEFT":
            return .left

        case "UPSIDE_DOWN":
            return .upsideDown

        case "LANDSCAPE_RIGHT":
            return .right

        default:
            return nil
        }
    }

    /// The log has times but no dates, so a time is taken as the one nearest the recording's start
    /// (which a recording that runs past midnight needs).
    private func date(hour: Substring, minute: Substring, second: Substring) -> Date? {
        guard let hour = Int(hour), let minute = Int(minute), let second = Double(second) else {
            return nil
        }

        let calendar = Calendar.current
        let halfDay = 12.0 * 60 * 60

        guard let sameDay = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: self.recordingStart) else {
            return nil
        }

        let time = sameDay.addingTimeInterval(second)
        let distance = time.timeIntervalSince(self.recordingStart)

        if abs(distance) <= halfDay {
            return time
        }

        return calendar.date(byAdding: .day, value: distance > 0 ? -1 : 1, to: time)
    }
}
