//
//  TouchFrame.swift
//  TapCap
//
//  Created on 12/16/26.
//

/// Everything to draw for one moment of the video: distortions (drawn first, under everything),
/// shapes (discs, rings, lines), rings of fire, and the fire trails swipes leave.
public struct TouchFrame: Equatable, Sendable {
    public var distortions: [DistortionBatch] = []
    public var shapes: [ShapeDraw] = []
    public var fires: [FireDraw] = []
    public var fireTrails: [FireTrailDraw] = []

    /// The trails' points along their paths (x, y, heat, unused), which each `FireTrailDraw`
    /// indexes into.
    public var trailPoints: [SIMD4<Float>] = []

    public var isEmpty: Bool {
        return self.distortions.isEmpty && self.shapes.isEmpty && self.fires.isEmpty && self.fireTrails.isEmpty
    }

    public init() {
    }

    /// Adds one draw of a distortion (its own GPU struct, see `Distortion`).
    public mutating func add<Draw>(distortion effect: Effect, draw: Draw) {
        // Padded to the struct's stride, as an array of them is laid out in a Metal buffer.
        var bytes = withUnsafeBytes(of: draw) { raw in
            return Array(raw)
        }

        bytes.append(contentsOf: [UInt8](repeating: 0, count: MemoryLayout<Draw>.stride - bytes.count))

        if let index = self.distortions.firstIndex(where: { batch in
            return batch.effect == effect
        }) {
            self.distortions[index].bytes.append(contentsOf: bytes)
            self.distortions[index].count += 1
        } else {
            self.distortions.append(DistortionBatch(effect: effect, bytes: bytes, count: 1, stride: bytes.count))
        }
    }

    /// A distortion's draws, as their GPU struct.
    public func draws<Draw>(of effect: Effect, as type: Draw.Type) -> [Draw] {
        guard let batch = self.distortions.first(where: { batch in
            return batch.effect == effect
        }) else {
            return []
        }

        return (0..<batch.count).map { index in
            return batch.bytes.withUnsafeBytes { bytes in
                return bytes.loadUnaligned(fromByteOffset: index * batch.stride, as: Draw.self)
            }
        }
    }
}

/// One distortion's draws for a frame, as the raw bytes of its GPU struct (each distortion has
/// its own), so they can be copied straight into a Metal buffer for its pipeline.
public struct DistortionBatch: Equatable, Sendable {
    public let effect: Effect
    public var bytes: [UInt8]
    public var count: Int

    /// Bytes per draw.
    public let stride: Int
}
