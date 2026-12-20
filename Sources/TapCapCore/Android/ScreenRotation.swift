//
//  ScreenRotation.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

/// How an Android screen is turned from upright, by the number Android gives it (`user_rotation`).
public enum ScreenRotation: Int, Sendable {
    case upright = 0
    case left = 1
    case upsideDown = 2
    case right = 3

    /// The size of the screen as it's turned.
    ///
    /// - Parameter screen: the upright screen's size, in pixels.
    func turned(screen: CGSize) -> CGSize {
        switch self {
        case .upright, .upsideDown:
            return screen

        case .left, .right:
            return CGSize(width: screen.height, height: screen.width)
        }
    }

    /// Where a point on the turned screen is on the upright one.
    ///
    /// - Parameter screen: the upright screen's size, in pixels.
    func upright(point: VideoPoint, screen: CGSize) -> VideoPoint {
        switch self {
        case .upright:
            return point

        case .left:
            return VideoPoint(x: screen.width - point.y, y: point.x)

        case .upsideDown:
            return VideoPoint(x: screen.width - point.x, y: screen.height - point.y)

        case .right:
            return VideoPoint(x: point.y, y: screen.height - point.x)
        }
    }

    /// How a player turns upright frames to show them as the screen was turned.
    ///
    /// - Parameter screen: the upright screen's size, in pixels.
    func transform(screen: CGSize) -> CGAffineTransform {
        switch self {
        case .upright:
            return .identity

        case .left:
            return CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: screen.width)

        case .upsideDown:
            return CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: screen.width, ty: screen.height)

        case .right:
            return CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: screen.height, ty: 0)
        }
    }
}
