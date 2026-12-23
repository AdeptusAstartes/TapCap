//
//  TouchRenderer.swift
//  TapCap
//
//  Created on 12/15/26.
//

import CoreVideo
import Foundation
import Metal

public enum TouchRendererError: Error, CustomStringConvertible {
    case noMetalDevice
    case setupFailed(String)
    case textureFailed(CVReturn)

    public var description: String {
        switch self {
        case .noMetalDevice:
            return "This Mac has no Metal GPU available."

        case .setupFailed(let what):
            return "Couldn't set up Metal: \(what)."

        case .textureFailed(let status):
            return "Couldn't wrap a video frame for Metal (CoreVideo error \(status))."
        }
    }
}

/// Draws shapes into video frames on the GPU. The CLI's exports and the app's live preview
/// both use this, so what's previewed is what's exported.
///
/// Output is premultiplied alpha, BGRA, 8 bits per channel.
///
/// Sendable because everything it holds is set once and thread-safe: Metal's device, queue, and
/// pipeline state, and the CoreVideo texture cache.
public final class TouchRenderer: @unchecked Sendable {
    public let device: MTLDevice
    public let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private let firePipeline: MTLRenderPipelineState
    private let fireTrailPipeline: MTLRenderPipelineState

    // Each distortion draws with its own pipeline (see `Distortion`).
    private let distortionPipelines: [Effect: MTLRenderPipelineState]
    private let textureCache: CVMetalTextureCache

    public init() throws {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw TouchRendererError.noMetalDevice
        }

        guard let queue = device.makeCommandQueue() else {
            throw TouchRendererError.setupFailed("no command queue")
        }

        let library = try device.makeLibrary(source: Shaders.source, options: nil)
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "shapeVertex")
        descriptor.fragmentFunction = library.makeFunction(name: "shapeFragment")

        // Premultiplied "over": each shape is composited on what's already there.
        let attachment = descriptor.colorAttachments[0]!
        attachment.pixelFormat = .bgra8Unorm
        attachment.isBlendingEnabled = true
        attachment.sourceRGBBlendFactor = .one
        attachment.sourceAlphaBlendFactor = .one
        attachment.destinationRGBBlendFactor = .oneMinusSourceAlpha
        attachment.destinationAlphaBlendFactor = .oneMinusSourceAlpha

        var cache: CVMetalTextureCache?
        let status = CVMetalTextureCacheCreate(nil, nil, device, nil, &cache)

        guard status == kCVReturnSuccess, let cache else {
            throw TouchRendererError.textureFailed(status)
        }

        self.device = device
        self.queue = queue
        self.pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        descriptor.vertexFunction = library.makeFunction(name: "fireVertex")
        descriptor.fragmentFunction = library.makeFunction(name: "fireFragment")
        self.firePipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        descriptor.vertexFunction = library.makeFunction(name: "fireTrailVertex")
        descriptor.fragmentFunction = library.makeFunction(name: "fireTrailFragment")
        self.fireTrailPipeline = try device.makeRenderPipelineState(descriptor: descriptor)

        var distortionPipelines: [Effect: MTLRenderPipelineState] = [:]

        for effect in Effect.allCases {
            guard let distortion = effect.type as? any Distortion.Type else {
                continue
            }

            guard let vertex = library.makeFunction(name: distortion.vertexFunction),
                  let fragment = library.makeFunction(name: distortion.fragmentFunction) else {
                throw TouchRendererError.setupFailed("\(effect.title)'s shader has no \(distortion.vertexFunction) or \(distortion.fragmentFunction)")
            }

            descriptor.vertexFunction = vertex
            descriptor.fragmentFunction = fragment
            distortionPipelines[effect] = try device.makeRenderPipelineState(descriptor: descriptor)
        }

        self.distortionPipelines = distortionPipelines
        self.textureCache = cache
    }

    /// Draws a frame's touches into a BGRA pixel buffer and waits for the GPU to finish.
    ///
    /// - Parameters:
    ///   - clear: true starts from transparent (an overlay frame); false draws over what's in the buffer (footage).
    ///   - footage: the recording at this moment, for distortion effects; without it they're left out.
    public func render(frame: TouchFrame, into pixelBuffer: CVPixelBuffer, clear: Bool, footage: CVPixelBuffer? = nil) throws {
        let texture = try self.wrap(pixelBuffer: pixelBuffer)
        let source = try footage.map { footage in
            return try self.wrap(pixelBuffer: footage)
        }

        guard let commandBuffer = self.queue.makeCommandBuffer() else {
            throw TouchRendererError.setupFailed("no command buffer")
        }

        try self.encode(frame: frame, into: CVMetalTextureGetTexture(texture)!, clear: clear, commandBuffer: commandBuffer,
                   footage: source.flatMap { source in
                       return CVMetalTextureGetTexture(source)
                   })
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()

        // The CVMetalTextures have to outlive the GPU work that uses them.
        withExtendedLifetime((texture, source)) {
        }
    }

    /// Copies one frame into another, then draws the touches on top. Used for the preview, so the
    /// footage that was read is never written to.
    public func render(frame: TouchFrame, over footage: CVPixelBuffer, into pixelBuffer: CVPixelBuffer) throws {
        let source = try self.wrap(pixelBuffer: footage)
        let destination = try self.wrap(pixelBuffer: pixelBuffer)

        guard let commandBuffer = self.queue.makeCommandBuffer(), let blit = commandBuffer.makeBlitCommandEncoder() else {
            throw TouchRendererError.setupFailed("no command buffer")
        }

        let destinationTexture = CVMetalTextureGetTexture(destination)!
        let sourceTexture = CVMetalTextureGetTexture(source)!
        blit.copy(from: sourceTexture, to: destinationTexture)
        blit.endEncoding()

        try self.encode(frame: frame, into: destinationTexture, clear: false, commandBuffer: commandBuffer, footage: sourceTexture)
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()

        withExtendedLifetime((source, destination)) {
        }
    }

    /// Encodes a frame's touches into any BGRA texture (the app's preview passes its drawable).
    /// Distortions are drawn first (under everything), then shapes, then fires. Distortions read
    /// `footage`, which must be the target's size and a different texture from it; without it
    /// they're left out.
    public func encode(frame: TouchFrame, into texture: MTLTexture, clear: Bool, commandBuffer: MTLCommandBuffer,
                       footage: MTLTexture? = nil) throws {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = texture
        pass.colorAttachments[0].loadAction = clear ? .clear : .load
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.colorAttachments[0].storeAction = .store

        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else {
            throw TouchRendererError.setupFailed("no render encoder")
        }

        var viewport = SIMD2<Float>(Float(texture.width), Float(texture.height))

        if let footage {
            for batch in frame.distortions {
                guard let pipeline = self.distortionPipelines[batch.effect] else {
                    continue
                }

                let draws = try self.makeBuffer(array: batch.bytes)
                encoder.setRenderPipelineState(pipeline)
                encoder.setVertexBuffer(draws, offset: 0, index: 0)
                encoder.setVertexBytes(&viewport, length: MemoryLayout<SIMD2<Float>>.size, index: 1)
                encoder.setFragmentBuffer(draws, offset: 0, index: 0)
                encoder.setFragmentTexture(footage, index: 0)
                encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: batch.count)
            }
        }

        if !frame.shapes.isEmpty {
            let buffer = try self.makeBuffer(array: frame.shapes)
            encoder.setRenderPipelineState(self.pipeline)
            encoder.setVertexBuffer(buffer, offset: 0, index: 0)
            encoder.setVertexBytes(&viewport, length: MemoryLayout<SIMD2<Float>>.size, index: 1)
            encoder.setFragmentBuffer(buffer, offset: 0, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: frame.shapes.count)
        }

        // Trails go under the rings they lead to.
        if !frame.fireTrails.isEmpty && !frame.trailPoints.isEmpty {
            let trails = try self.makeBuffer(array: frame.fireTrails)
            let points = try self.makeBuffer(array: frame.trailPoints)
            encoder.setRenderPipelineState(self.fireTrailPipeline)
            encoder.setVertexBuffer(trails, offset: 0, index: 0)
            encoder.setVertexBytes(&viewport, length: MemoryLayout<SIMD2<Float>>.size, index: 1)
            encoder.setFragmentBuffer(trails, offset: 0, index: 0)
            encoder.setFragmentBuffer(points, offset: 0, index: 2)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: frame.fireTrails.count)
        }

        if !frame.fires.isEmpty {
            let fires = try self.makeBuffer(array: frame.fires)
            encoder.setRenderPipelineState(self.firePipeline)
            encoder.setVertexBuffer(fires, offset: 0, index: 0)
            encoder.setVertexBytes(&viewport, length: MemoryLayout<SIMD2<Float>>.size, index: 1)
            encoder.setFragmentBuffer(fires, offset: 0, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: frame.fires.count)
        }

        encoder.endEncoding()
    }

    /// A GPU copy of an array of plain values.
    private func makeBuffer<Element>(array: [Element]) throws -> MTLBuffer {
        let length = MemoryLayout<Element>.stride * array.count

        guard let buffer = array.withUnsafeBytes({ bytes in
            return self.device.makeBuffer(bytes: bytes.baseAddress!, length: length)
        }) else {
            throw TouchRendererError.setupFailed("no buffer")
        }

        return buffer
    }

    /// A Metal view of a BGRA pixel buffer. Keep the returned CVMetalTexture alive while the GPU uses it.
    public func wrap(pixelBuffer: CVPixelBuffer) throws -> CVMetalTexture {
        var texture: CVMetalTexture?
        let attributes = [kCVMetalTextureUsage: MTLTextureUsage([.renderTarget, .shaderRead, .shaderWrite]).rawValue] as CFDictionary
        let status = CVMetalTextureCacheCreateTextureFromImage(nil, textureCache, pixelBuffer, attributes, .bgra8Unorm,
                                                               CVPixelBufferGetWidth(pixelBuffer), CVPixelBufferGetHeight(pixelBuffer), 0, &texture)

        guard status == kCVReturnSuccess, let texture else {
            throw TouchRendererError.textureFailed(status)
        }

        return texture
    }
}
