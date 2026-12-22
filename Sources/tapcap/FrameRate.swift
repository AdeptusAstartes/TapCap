//
//  FrameRate.swift
//  TapCap
//
//  Created on 12/22/26.
//

import TapCapCore
import ArgumentParser

/// The frame rates videos can be rendered at, for one take or render that shouldn't follow the app's setting.
enum FrameRate: Int, CaseIterable, Decodable, ExpressibleByArgument, Sendable {
    case thirty = 30
    case sixty = 60

    static let help = "Render at this many frames a second, instead of what TapCap's Settings say (60, unless that's been turned off). App Store previews are always 30."

    /// The one given, or the setting's.
    static func chosen(given: FrameRate?) -> Int {
        return given?.rawValue ?? TapCapState.load().frameRate
    }
}
