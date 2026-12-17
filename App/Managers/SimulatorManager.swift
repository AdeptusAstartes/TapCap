//
//  SimulatorManager.swift
//  Adept
//
//  Created on 12/15/26.
//

import AdeptCore
import AppKit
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

/// Talks to the iOS Simulator (through AdeptCore's `Simulator`) and the test runner. Not a
/// singleton: it keeps no state.
@MainActor
final class SimulatorManager {

    /// The apps that show simulators' windows: Xcode 27's Device Hub, and the Simulator app before it.
    private static let simulatorAppIDs = ["com.apple.dt.Devices", "com.apple.iphonesimulator"]

    /// Hides the apps showing simulators (as ⌘H would) and returns the ones that were showing, to
    /// show again with `show(apps:)`.
    func hideSimulatorApps() -> [NSRunningApplication] {
        let showing = Self.simulatorAppIDs.flatMap { identifier in
            return NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
        }.filter { app in
            return !app.isHidden
        }

        for app in showing {
            app.hide()
        }

        return showing
    }

    func show(apps: [NSRunningApplication]) {
        for app in apps {
            app.unhide()
        }
    }

    /// The simulators that are booted right now.
    func bootedDevices() async throws -> [SimulatorDevice] {
        return try await Simulator.bootedDevices()
    }

    /// Why a take would fail because of something already running on a simulator (a Maestro
    /// driver), or nil if nothing is.
    func leftoverProblem(runner: any TestRunner, device: SimulatorDevice) async -> String? {
        return await runner.leftoverProblem(device: device)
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

    /// A stand-in app screen on a black or white background, for previewing effects that bend
    /// the app: a faint grid and rows of colored icons and text bars, so ripples and lenses
    /// have something to bend.
    static func makePatternFrame(width: Int, height: Int, gray: CGFloat) throws -> CVPixelBuffer {
        let frame = try self.makeFrame(width: width, height: height)
        let ink = gray > 0.5 ? 0.0 : 1.0
        let colors = [
            CGColor(red: 0.0, green: 0.48, blue: 1.0, alpha: 1),
            CGColor(red: 1.0, green: 0.58, blue: 0.0, alpha: 1),
            CGColor(red: 0.2, green: 0.78, blue: 0.35, alpha: 1),
            CGColor(red: 1.0, green: 0.23, blue: 0.19, alpha: 1),
            CGColor(red: 0.69, green: 0.32, blue: 0.87, alpha: 1)
        ]

        self.draw(into: frame) { context in
            context.setFillColor(CGColor(gray: gray, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))

            // A faint grid.
            context.setStrokeColor(CGColor(gray: ink, alpha: 0.12))
            context.setLineWidth(1)

            for line in stride(from: 0, through: max(width, height), by: 25) {
                context.move(to: CGPoint(x: line, y: 0))
                context.addLine(to: CGPoint(x: line, y: height))
                context.move(to: CGPoint(x: 0, y: line))
                context.addLine(to: CGPoint(x: width, y: line))
            }

            context.strokePath()

            // Rows like a settings list: an icon, a title and a shorter subtitle.
            let rowHeight = 70.0

            for (index, top) in stride(from: 20.0, to: Double(height) - rowHeight, by: rowHeight + 12).enumerated() {
                let icon = CGRect(x: 30, y: top + 10, width: 50, height: 50)
                context.setFillColor(colors[index % colors.count])
                context.addPath(CGPath(roundedRect: icon, cornerWidth: 12, cornerHeight: 12, transform: nil))
                context.fillPath()

                context.setFillColor(CGColor(gray: ink, alpha: 0.75))
                context.addPath(CGPath(roundedRect: CGRect(x: 100, y: top + 16, width: Double(width) - 180 - Double(index % 3) * 40, height: 14),
                                       cornerWidth: 7, cornerHeight: 7, transform: nil))
                context.fillPath()

                context.setFillColor(CGColor(gray: ink, alpha: 0.35))
                context.addPath(CGPath(roundedRect: CGRect(x: 100, y: top + 40, width: Double(width) / 2 - Double(index % 2) * 50, height: 10),
                                       cornerWidth: 5, cornerHeight: 5, transform: nil))
                context.fillPath()
            }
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
