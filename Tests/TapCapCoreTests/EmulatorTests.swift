//
//  EmulatorTests.swift
//  TapCap
//
//  Created on 12/17/26.
//

import AVFoundation
import Foundation
import Testing
@testable import TapCapCore

struct EmulatorTests {

    // MARK: - Finding emulators
    @Test func listsOnlyEmulatorsThatHaveStarted() {
        let list = """
        List of devices attached
        emulator-5554\tdevice
        emulator-5556\toffline
        0A1B2C3D4E5F\tdevice

        """

        #expect(Emulator.serials(list: list) == ["emulator-5554"])
    }

    @Test func readsTheDisplay() {
        let display = Emulator.display(wm: "Physical size: 1280x2856\nPhysical density: 480\n")
        #expect(display == DeviceDisplay(width: 1280, height: 2856, scale: 3))

        let changed = Emulator.display(wm: "Physical size: 1280x2856\nPhysical density: 480\nOverride density: 400\n")
        #expect(changed?.scale == 2.5)
    }

    // MARK: - Images

    /// A 2×3 image as the emulator sends it: red at the top left, green at the top right, the rest black.
    /// It's been turned by the emulator, and `turns` says how to turn it back.
    func message(width: UInt8, height: UInt8, turns: UInt8, red: Int, green: Int, seconds: Double = 1) -> Data {
        var pixels = [UInt8](repeating: 0, count: 18)
        pixels[red * 3] = 255
        pixels[green * 3 + 1] = 255

        var microseconds = UInt64(seconds * 1_000_000)
        var time: [UInt8] = []

        while microseconds >= 0x80 {
            time.append(UInt8(microseconds & 0x7F) | 0x80)
            microseconds >>= 7
        }

        time.append(UInt8(microseconds))

        let format: [UInt8] = [0x08, 2, 0x12, 2, 0x08, turns, 0x18, width, 0x20, height]
        return Data([0x0A, UInt8(format.count)] + format + [0x22, 18] + pixels + [0x30] + time)
    }

    func pool(size: CGSize) -> CVPixelBufferPool? {
        var pool: CVPixelBufferPool?
        CVPixelBufferPoolCreate(nil, nil, [
            kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey: size.width,
            kCVPixelBufferHeightKey: size.height
        ] as CFDictionary, &pool)
        return pool
    }

    /// The four ways the emulator sends the same upright image, by the corners its top edge went to.
    @Test(arguments: [
        (2, 3, 0, 0, 1),
        (3, 2, 1, 3, 0),
        (2, 3, 2, 5, 4),
        (3, 2, 3, 2, 5)
    ] as [(UInt8, UInt8, UInt8, Int, Int)])
    func turnsImagesUpright(width: UInt8, height: UInt8, turns: UInt8, red: Int, green: Int) throws {
        let image = try #require(EmulatorImage(message: self.message(width: width, height: height, turns: turns, red: red, green: green)))
        #expect(image.size == CGSize(width: 2, height: 3))
        #expect(image.time == Date(timeIntervalSince1970: 1))

        let buffer = try image.makeBuffer(pool: self.pool(size: image.size))
        CVPixelBufferLockBaseAddress(buffer, .readOnly)

        defer {
            CVPixelBufferUnlockBaseAddress(buffer, .readOnly)
        }

        let bytes = try #require(CVPixelBufferGetBaseAddress(buffer)).assumingMemoryBound(to: UInt8.self)

        // Blue, green, red, alpha.
        #expect(Array(UnsafeBufferPointer(start: bytes, count: 8)) == [0, 0, 255, 255, 0, 255, 0, 255])
    }

    @Test func rejectsACutOffImage() {
        let message = self.message(width: 2, height: 3, turns: 0, red: 0, green: 1)
        #expect(EmulatorImage(message: message.prefix(20)) == nil)
    }

    // MARK: - Rotation

    /// Players have to show the upright frame's point where it was on the turned screen.
    @Test(arguments: [ScreenRotation.upright, .left, .upsideDown, .right])
    func videosTurnBackToHowTheScreenWas(rotation: ScreenRotation) {
        let screen = CGSize(width: 1280, height: 2856)
        let turned = VideoPoint(x: 300, y: 200)
        let upright = rotation.upright(point: turned, screen: screen)

        #expect(CGPoint(x: upright.x, y: upright.y).applying(rotation.transform(screen: screen)) == CGPoint(x: 300, y: 200))
    }
}
