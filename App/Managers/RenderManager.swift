//
//  RenderManager.swift
//  TapCap
//
//  Created on 12/15/26.
//

import TapCapCore
import CoreGraphics
import Foundation
import VideoToolbox

/// The GPU renderer, shared by everything in the app. A singleton because there's one GPU and
/// setting it up compiles the shaders.
@MainActor
final class RenderManager {
    static let shared = RenderManager()

    /// Nil if Metal couldn't be set up; `setupError` says why.
    let renderer: TouchRenderer?
    let setupError: String?

    // Each style's picture, once it's been drawn, for dark mode and for light.
    private var darkPictures: [IndicatorKind: CGImage] = [:]
    private var lightPictures: [IndicatorKind: CGImage] = [:]

    private init() {
        do {
            self.renderer = try TouchRenderer()
            self.setupError = nil
        } catch {
            self.renderer = nil
            self.setupError = String(describing: error)
        }
    }

    /// A style's own look, partway through a tap: white on dark gray, or black on light gray. Drawn as the videos
    /// are, so a new style needs no artwork. Nil if it can't be drawn.
    func picture(kind: IndicatorKind, isDark: Bool) -> CGImage? {
        if let picture = isDark ? self.darkPictures[kind] : self.lightPictures[kind] {
            return picture
        }

        let size = PreviewGesture.canvasSize
        var style = TouchStyle.tuned(kind: kind)
        style.color = isDark ? "#FFFFFF" : "#000000"
        let overlay = TouchOverlay(touches: [PreviewGesture.tap.touch()], style: style)

        guard let renderer = self.renderer,
              let canvas = try? FrameMaker.makeSolidFrame(width: size, height: size, gray: isDark ? 0.14 : 0.9),
              (try? renderer.render(frame: overlay.frame(at: kind.indicator.pictureTime), into: canvas, clear: false)) != nil else {
            return nil
        }

        var image: CGImage?
        VTCreateCGImageFromCVPixelBuffer(canvas, options: nil, imageOut: &image)

        // Just the middle, around the touch, in the tile's shape.
        let height = size / 2
        let width = height * 5 / 4
        let picture = image?.cropping(to: CGRect(x: (size - width) / 2, y: (size - height) / 2, width: width, height: height))

        if isDark {
            self.darkPictures[kind] = picture
        } else {
            self.lightPictures[kind] = picture
        }

        return picture
    }
}
