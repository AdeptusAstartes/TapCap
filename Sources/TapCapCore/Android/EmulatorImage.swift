//
//  EmulatorImage.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Accelerate
import CoreVideo

/// One image of an emulator's screen, as its gRPC server sends it.
struct EmulatorImage {

    /// When the emulator drew it, on the Mac's clock.
    let time: Date

    /// Three bytes a pixel: red, green, blue.
    private let pixels: Data
    private let width: Int
    private let height: Int

    /// Quarter turns clockwise that put the image upright. The emulator turns its images only when
    /// the emulator itself is turned (its rotate button), not when an app or a test turns the screen.
    private let turns: Int

    /// The upright image's size in pixels.
    var size: CGSize {
        return self.turns % 2 == 0 ? CGSize(width: self.width, height: self.height) : CGSize(width: self.height, height: self.width)
    }

    /// Reads an `Image` message: format = 1 (with rotation = 2, width = 3, height = 4), image = 4,
    /// timestampUs = 6. Nil if it isn't a whole image.
    init?(message: Data) {
        var time: Date?
        var pixels = Data()
        var width = 0
        var height = 0
        var turns = 0

        for field in ProtobufFields(data: message) {
            if field.id == 4, let data = field.data {
                pixels = data
            } else if field.id == 6, let microseconds = field.number {
                time = Date(timeIntervalSince1970: Double(microseconds) / 1_000_000)
            } else if field.id == 1, let format = field.message {
                for part in format {
                    if part.id == 2 {
                        turns = Int(part.message?.first { rotation in
                            return rotation.id == 1
                        }?.number ?? 0)
                    } else if part.id == 3 {
                        width = Int(part.number ?? 0)
                    } else if part.id == 4 {
                        height = Int(part.number ?? 0)
                    }
                }
            }
        }

        guard let time, width > 0, height > 0, pixels.count == width * height * 3, (0..<4).contains(turns) else {
            return nil
        }

        self.time = time
        self.pixels = pixels
        self.width = width
        self.height = height
        self.turns = turns
    }

    /// The image, upright, in a BGRA buffer from a pool of its size.
    func makeBuffer(pool: CVPixelBufferPool?) throws -> CVPixelBuffer {
        var buffer: CVPixelBuffer?

        if let pool {
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
        }

        guard let buffer else {
            throw VideoError.noPixelBuffer
        }

        CVPixelBufferLockBaseAddress(buffer, [])

        defer {
            CVPixelBufferUnlockBaseAddress(buffer, [])
        }

        var target = vImage_Buffer(data: CVPixelBufferGetBaseAddress(buffer), height: vImagePixelCount(CVPixelBufferGetHeight(buffer)),
                                   width: vImagePixelCount(CVPixelBufferGetWidth(buffer)), rowBytes: CVPixelBufferGetBytesPerRow(buffer))

        self.pixels.withUnsafeBytes { bytes in
            var source = vImage_Buffer(data: UnsafeMutableRawPointer(mutating: bytes.baseAddress), height: vImagePixelCount(self.height),
                                       width: vImagePixelCount(self.width), rowBytes: self.width * 3)

            if self.turns == 0 {
                vImageConvert_RGB888toBGRA8888(&source, nil, 255, &target, false, vImage_Flags(kvImageNoFlags))
                return
            }

            var turned = vImage_Buffer()
            vImageBuffer_Init(&turned, source.height, source.width, 32, vImage_Flags(kvImageNoFlags))
            vImageConvert_RGB888toBGRA8888(&source, nil, 255, &turned, false, vImage_Flags(kvImageNoFlags))

            // vImage counts quarter turns the other way.
            vImageRotate90_ARGB8888(&turned, &target, UInt8(4 - self.turns), [0, 0, 0, 255], vImage_Flags(kvImageNoFlags))
            free(turned.data)
        }

        return buffer
    }
}
