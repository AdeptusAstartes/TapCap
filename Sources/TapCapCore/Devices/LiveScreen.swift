//
//  LiveScreen.swift
//  TapCap
//
//  Created on 12/17/26.
//

import CoreGraphics
import CoreVideo

/// A device's screen as it is right now, for the live view. It stays connected until it's stopped.
public protocol LiveScreen: AnyObject, Sendable {

    /// The screen's size in pixels.
    var size: CGSize { get }

    /// The screen's latest frame (BGRA, usable by Metal), or nil before the first one.
    func currentFrame() -> CVPixelBuffer?

    /// Disconnects from the device.
    func stop()
}
