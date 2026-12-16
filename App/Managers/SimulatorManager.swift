//
//  SimulatorManager.swift
//  Adept
//
//  Created on 12/15/26.
//

import AdeptCore
import CoreGraphics
import CoreVideo
import Foundation
import ImageIO

enum ScreenshotError: Error, CustomStringConvertible {
    case unreadable

    var description: String {
        return "The simulator's screenshot couldn't be read."
    }
}

/// Talks to the iOS Simulator (through AdeptCore's `Simulator`) and Maestro's driver. Not a
/// singleton: it keeps no state.
@MainActor
final class SimulatorManager {

    /// The simulators that are booted right now.
    func bootedDevices() async throws -> [SimulatorDevice] {
        return try await Simulator.bootedDevices()
    }

    /// Whether a Maestro driver is already running on a simulator (which would make a take fail).
    func hasRunningDriver(udid: String) async -> Bool {
        return (try? await Maestro.driver(udid: udid)) != nil
    }

    /// A live view of a simulator's screen.
    func liveScreen(udid: String) async throws -> SimulatorScreen {
        return try await SimulatorScreen(udid: udid)
    }

    /// A screenshot of a simulator's screen, at full resolution, as a BGRA frame.
    func screenshot(udid: String) async throws -> CVPixelBuffer {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("adept-screenshot-\(UUID().uuidString).png")

        defer {
            try? FileManager.default.removeItem(at: file)
        }

        try await Simulator.screenshot(udid: udid, to: file)

        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw ScreenshotError.unreadable
        }

        return try Frames.makeFrame(image: image)
    }
}

/// Makes Metal-compatible BGRA frames.
enum Frames {

    static func makeFrame(width: Int, height: Int) throws -> CVPixelBuffer {
        var buffer: CVPixelBuffer?
        let attributes = [
            kCVPixelBufferMetalCompatibilityKey: true,
            kCVPixelBufferIOSurfacePropertiesKey: [String: Any]()
        ] as CFDictionary
        CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, attributes, &buffer)

        guard let buffer else {
            throw ScreenshotError.unreadable
        }

        return buffer
    }

    /// An image drawn into a new frame of its own size.
    static func makeFrame(image: CGImage) throws -> CVPixelBuffer {
        let frame = try self.makeFrame(width: image.width, height: image.height)
        self.draw(into: frame) { context in
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }

        return frame
    }

    /// A plain dark frame the size of an iPhone 18 Pro screen, for when no simulator is booted.
    static func makeBlankFrame() throws -> CVPixelBuffer {
        let frame = try self.makeFrame(width: 1206, height: 2622)
        self.draw(into: frame) { context in
            context.setFillColor(CGColor(gray: 0.16, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: 1206, height: 2622))
        }

        return frame
    }

    /// A frame of one shade of gray (0 is black, 1 is white).
    static func makeSolidFrame(width: Int, height: Int, gray: CGFloat) throws -> CVPixelBuffer {
        let frame = try self.makeFrame(width: width, height: height)
        self.draw(into: frame) { context in
            context.setFillColor(CGColor(gray: gray, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }

        return frame
    }

    private static func draw(into frame: CVPixelBuffer, drawing: (CGContext) -> Void) {
        CVPixelBufferLockBaseAddress(frame, [])

        defer {
            CVPixelBufferUnlockBaseAddress(frame, [])
        }

        let bitmapInfo = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        let context = CGContext(data: CVPixelBufferGetBaseAddress(frame), width: CVPixelBufferGetWidth(frame), height: CVPixelBufferGetHeight(frame),
                                bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(frame),
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: bitmapInfo)

        if let context {
            drawing(context)
        }
    }
}
