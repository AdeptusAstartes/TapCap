//
//  FrameSource.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import CoreVideo
import Foundation

/// What a `MetalView` shows: a frame (a screenshot, or the video at the current moment) and
/// the touches to draw over it.
@MainActor
protocol FrameSource: AnyObject {
    func currentFrame() -> CVPixelBuffer?
    func currentTouches() -> TouchFrame

    /// The size the touches are placed in, when the frame is smaller (a half-size frame from
    /// the screen history). Nil when it's the frame's own size.
    func canvasSize() -> CGSize?

    /// Draws the touches; nil if there's no GPU to draw with.
    var renderer: TouchRenderer? { get }
}

extension FrameSource {
    var renderer: TouchRenderer? {
        return RenderManager.shared.renderer
    }

    func canvasSize() -> CGSize? {
        return nil
    }
}
