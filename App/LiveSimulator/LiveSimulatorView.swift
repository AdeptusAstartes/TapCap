//
//  LiveSimulatorView.swift
//  Adept
//
//  Created on 12/15/26.
//

import AdeptCore
import CoreVideo
import MetalKit
import MetalPerformanceShaders
import SwiftUI

/// The simulator screenshot with touches drawn over it, and a status bar.
struct LiveSimulatorView: View {
    @Bindable var viewModel: LiveSimulatorViewModel

    private var followingText: String {
        if self.viewModel.delay == 0 {
            return "No live view delay: the simulator shows as it is, and each touch is drawn when it reaches Adept, a little after it happened."
        }

        if self.viewModel.isManualTake {
            return "Make your touches in the Simulator window. This view shows them \(self.delayText) later, drawn in your style."
        }

        return "This view runs \(self.delayText) behind the simulator, so every touch shows exactly when it happened."
    }

    // "0.25 s"
    private var delayText: String {
        return "\(self.viewModel.delay.formatted(.number.precision(.fractionLength(0...2)))) s"
    }

    var body: some View {
        VStack(spacing: 0) {
            if self.viewModel.isFollowingTake {
                Label(self.followingText, systemImage: "clock.arrow.circlepath")
                    .font(.callout)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.yellow.opacity(0.18))
            }

            if self.viewModel.lateTouches > 0 {
                HStack(alignment: .top) {
                    Label("\(self.viewModel.lateTouches) \(self.viewModel.lateTouches == 1 ? "touch" : "touches") reached Adept later than the live view delay (\(self.delayText)), so \(self.viewModel.lateTouches == 1 ? "it was" : "they were") drawn late here. Your videos aren't affected. You can raise the delay in Settings.",
                          systemImage: "exclamationmark.triangle")
                        .font(.callout)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    SettingsLink {
                        Text("Settings…")
                    }

                    Button {
                        self.viewModel.dismissLateTouches()
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .buttonStyle(.borderless)
                    .help("Dismiss")
                }
                .padding(10)
                .background(.orange.opacity(0.18))
            }

            ZStack {
                Color.black

                if let background = self.viewModel.background {
                    let aspect = CGFloat(CVPixelBufferGetWidth(background)) / CGFloat(CVPixelBufferGetHeight(background))

                    GeometryReader { geometry in
                        ZStack {
                            MetalView(source: self.viewModel)

                            // Takes the mouse, so the Metal view underneath can't swallow it.
                            Color.clear
                                .contentShape(Rectangle())
                                .gesture(self.pressGesture(viewSize: geometry.size))
                        }
                    }
                    .aspectRatio(aspect, contentMode: .fit)
                    .padding(16)
                } else if self.viewModel.viewState == .loading {
                    ProgressView()
                }
            }

            HStack {
                Text(self.viewModel.statusText)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)

                Spacer()

                if !self.viewModel.isLive {
                    Button("Refresh from Simulator") {
                        Task {
                            await self.viewModel.refreshBackground()
                        }
                    }
                }
            }
            .padding(10)
        }
    }

    /// Mouse down, drag and up, passed to the view model as touches.
    private func pressGesture(viewSize: CGSize) -> some Gesture {
        return DragGesture(minimumDistance: 0)
            .onChanged { value in
                self.viewModel.pressChanged(start: value.startLocation, current: value.location, viewSize: viewSize)
            }
            .onEnded { value in
                self.viewModel.pressEnded(at: value.location, viewSize: viewSize)
            }
    }
}

/// What a `MetalView` shows: a frame (a screenshot, or the video at the current moment) and
/// the touches to draw over it.
@MainActor
protocol FrameSource: AnyObject {
    func currentFrame() -> CVPixelBuffer?
    func currentTouches() -> TouchFrame

    /// The size the touches are placed in, when the frame is smaller (a half-size frame from
    /// the screen history). Nil when it's the frame's own size.
    func canvasSize() -> CGSize?
}

extension FrameSource {
    func canvasSize() -> CGSize? {
        return nil
    }
}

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
        view.device = RenderManager.shared.renderer?.device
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
            guard let renderer = RenderManager.shared.renderer, let frame = self.source.currentFrame() else {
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
