//
//  Distortion.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

/// An effect that distorts the app's own pixels: it redraws the footage under the touch, bent its
/// own way, so the overlay video carries a copy of the app there. Only one is on at a time.
///
/// Each one draws with its own pipeline: its Metal code (`shaderSource`) defines a vertex and a
/// fragment function named after it ("rippleVertex", "rippleFragment"), reading an array of its
/// own draw struct, which it adds to the frame with `TouchFrame.add(distortion:draw:)`.
public protocol Distortion: TouchEffect {
}

extension Distortion {
    public static var isDistortion: Bool {
        return true
    }

    static var vertexFunction: String {
        return "\(self.effect.rawValue)Vertex"
    }

    static var fragmentFunction: String {
        return "\(self.effect.rawValue)Fragment"
    }
}
