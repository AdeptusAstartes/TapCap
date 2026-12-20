//
//  DeviceDisplay.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

/// A device's screen: its size in pixels (portrait) and its pixels per point.
public struct DeviceDisplay: Equatable, Sendable {
    public var width: Double
    public var height: Double
    public var scale: Double

    public init(width: Double, height: Double, scale: Double) {
        self.width = width
        self.height = height
        self.scale = scale
    }
}
