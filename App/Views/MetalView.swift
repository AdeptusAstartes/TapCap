//
//  MetalView.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import CoreVideo
import MetalKit
import MetalPerformanceShaders
import SwiftUI

/// A Metal view that draws a frame and the touches every display refresh. The drawable is the
/// frame's full size (for example 1206 × 2622), and the view scales it to fit, so what's shown
/// is exactly what an export would render.
struct MetalView: NSViewRepresentable {
    let source: any FrameSource

    func makeCoordinator() -> Coordinator {
        return Coordinator(source: self.source)
    }

    func makeNSView(context: Context) -> MTKView {
        let view = MTKView()
        view.device = self.source.renderer?.device
        view.colorPixelFormat = .bgra8Unorm
        view.framebufferOnly = false
        view.autoResizeDrawable = false
        view.preferredFramesPerSecond = 60
        view.delegate = context.coordinator
        return view
    }

    func updateNSView(_ view: MTKView, context: Context) {
        context.coordinator.source = self.source
    }

    @MainActor
    final class Coordinator: NSObject, MTKViewDelegate {
        var source: any FrameSource

        // The frame wrapped for Metal, kept until the frame changes.
        private var wrappedFrame: CVPixelBuffer?
        private var wrappedTexture: CVMetalTexture?

        // Scales a smaller frame up to full size, into a texture of its own (the scaler writes
        // from a compute shader, which a drawable may not allow), then copied to the drawable.
        private var scaler: MPSImageBilinearScale?
        private var scaled: MTLTexture?

        init(source: any FrameSource) {
            self.source = source
        }

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        }

        func draw(in view: MTKView) {
            guard let renderer = self.source.renderer, let frame = self.source.currentFrame() else {
                return
            }

            // The drawable follows the canvas (normally the frame's size); a new size takes
            // effect next refresh.
            let frameSize = CGSize(width: CVPixelBufferGetWidth(frame), height: CVPixelBufferGetHeight(frame))
            let canvasSize = self.source.canvasSize() ?? frameSize

            if view.drawableSize != canvasSize {
                view.drawableSize = canvasSize
                return
            }

            guard let drawable = view.currentDrawable, let commandBuffer = renderer.queue.makeCommandBuffer() else {
                return
            }

            if self.wrappedFrame !== frame {
                self.wrappedTexture = try? renderer.wrap(pixelBuffer: frame)
                self.wrappedFrame = frame
            }

            guard let wrapped = self.wrappedTexture, let frameTexture = CVMetalTextureGetTexture(wrapped) else {
                return
            }

            var background = frameTexture

            if frameTexture.width != drawable.texture.width || frameTexture.height != drawable.texture.height {
                guard let scaled = self.scaledTexture(like: drawable.texture, device: renderer.device) else {
                    return
                }

                if self.scaler == nil {
                    self.scaler = MPSImageBilinearScale(device: renderer.device)
                }

                self.scaler?.encode(commandBuffer: commandBuffer, sourceTexture: frameTexture, destinationTexture: scaled)
                background = scaled
            }

            guard let blit = commandBuffer.makeBlitCommandEncoder() else {
                return
            }

            blit.copy(from: background, to: drawable.texture)
            blit.endEncoding()

            // The frame (not the drawable it was copied into) is what distortion effects read.
            try? renderer.encode(frame: self.source.currentTouches(), into: drawable.texture, clear: false, commandBuffer: commandBuffer,
                                 footage: background)
            commandBuffer.present(drawable)
            commandBuffer.commit()
        }

        /// A full-size texture to scale frames into, made once per size.
        private func scaledTexture(like target: MTLTexture, device: MTLDevice) -> MTLTexture? {
            if let scaled = self.scaled, scaled.width == target.width, scaled.height == target.height {
                return scaled
            }

            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: target.pixelFormat, width: target.width,
                                                                      height: target.height, mipmapped: false)
            descriptor.usage = [.shaderRead, .shaderWrite]
            descriptor.storageMode = .private
            self.scaled = device.makeTexture(descriptor: descriptor)
            return self.scaled
        }
    }
}
