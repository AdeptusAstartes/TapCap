//
//  PerfettoTrace.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

/// Reads touches from a Perfetto trace, Android's system-wide recorder. Its
/// `android.input.inputevent` data source has every touch Android's input dispatcher handles, every
/// finger, whoever made it: Maestro, an instrumented test, or a person. Only Google APIs emulator
/// images offer that data source; Google Play images don't.
///
/// Positions are in the upright screen's pixels, however the screen is turned.
///
/// The trace is protobuf. These are the only parts read, by their numbers in Perfetto's `.proto`
/// files (tested with Android 17, API 37):
///
///     Trace.packet = 1
///       TracePacket.winscope_extensions = 112
///         android_input_event = 5
///           dispatcher_motion_event = 1
public enum PerfettoTrace {

    /// What happened to the finger an event is about, by `MotionEvent`'s numbers.
    private enum Action: UInt64 {
        case down = 0
        case up = 1
        case move = 2
        case cancel = 3
        case pointerDown = 5
        case pointerUp = 6
    }

    private struct Pointer {
        var finger = 0
        var x: Double?
        var y: Double?

        /// Whether it has more than a position: pressure or size.
        var hasDetails = false
    }

    /// The finger samples in a trace.
    ///
    /// - Parameter bootedAt: when the emulator's uptime was 0, on the Mac's clock. Events are timed
    ///   by uptime.
    public static func samples(trace: Data, bootedAt: Date) -> [FingerSample] {
        var samples: [FingerSample] = []

        for packet in ProtobufFields(data: trace).messages(id: 1) {
            for event in packet.messages(id: 112).flatMap({ extensions in
                return extensions.messages(id: 5)
            }) {
                for motion in event.messages(id: 1) {
                    samples += Self.samples(motion: motion, bootedAt: bootedAt)
                }
            }
        }

        return samples
    }

    private static func samples(motion: ProtobufFields, bootedAt: Date) -> [FingerSample] {
        var nanoseconds: UInt64 = 0
        var code: UInt64 = 0
        var display: UInt64 = 0
        var pointers: [Pointer] = []

        for field in motion {
            switch field.id {
            case 2:
                nanoseconds = field.number ?? 0

            case 4:
                code = field.number ?? 0

            case 6:
                display = field.number ?? 0

            case 9:
                if let message = field.message {
                    pointers.append(Self.pointer(message: message))
                }

            default:
                break
            }
        }

        // The low byte is the action. For a second finger landing or lifting, the next byte is
        // which of the event's pointers did.
        guard display == 0, let action = Action(rawValue: code & 0xFF) else {
            return []
        }

        let changed = Int(code >> 8 & 0xFF)
        let time = bootedAt.addingTimeInterval(Double(nanoseconds) / 1_000_000_000)

        return pointers.enumerated().compactMap { index, pointer in
            if (action == .pointerDown || action == .pointerUp) && index != changed {
                return nil
            }

            // Windows the touch isn't for get a copy with the position zeroed and nothing else.
            guard pointer.hasDetails, let x = pointer.x, let y = pointer.y else {
                return nil
            }

            let down = action == .down || action == .move || action == .pointerDown
            return FingerSample(time: time, finger: pointer.finger, down: down, point: VideoPoint(x: x, y: y))
        }
    }

    /// One finger: its ID and a list of axes, each with a number and a value.
    private static func pointer(message: ProtobufFields) -> Pointer {
        var pointer = Pointer()

        for field in message {
            if field.id == 2 {
                pointer.finger = Int(field.number ?? 0)
            }

            guard field.id == 1, let axis = field.message else {
                continue
            }

            var number: UInt64 = 0
            var value = 0.0

            for part in axis {
                if part.id == 1 {
                    number = part.number ?? 0
                } else if part.id == 2 {
                    value = part.float ?? 0
                }
            }

            switch number {
            case 0:
                pointer.x = value

            case 1:
                pointer.y = value

            default:
                pointer.hasDetails = true
            }
        }

        return pointer
    }
}
