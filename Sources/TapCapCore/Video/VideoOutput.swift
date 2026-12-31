//
//  VideoOutput.swift
//  TapCap
//
//  Created on 12/18/26.
//

import CoreGraphics

/// A size a take's videos can be made at besides their own, for where they're going. Each output is a folder in
/// the take with the same three videos as the original (`TakeVideo`), scaled evenly and centered: never stretched.
/// Square and 16:9 are letterboxed, with the project's letterbox color around the screen (clear around the touch
/// overlay). An App Store preview fills its frame when that cuts off almost nothing, as Apple's iMovie does.
public enum VideoOutput: String, Codable, CaseIterable, Sendable {

    /// The size App Store Connect accepts for the simulator's kind of screen. iOS only.
    case appStorePreview

    /// 1080×1080.
    case square

    /// 1920×1080.
    case widescreen

    /// The most of the screen an App Store preview cuts off to fill its frame, rather than letterbox it. Measured
    /// from iMovie's App Preview project: it fills an iPhone's preview, cutting 0.3% (a few pixels off the top and
    /// bottom), and letterboxes an 11-inch iPad's, which would lose 8%. Every iPhone, and the 13-inch iPad, is
    /// under this; the other iPads are letterboxed.
    static let mostCropped = 0.02

    /// The sizes App Store Connect accepts for app previews, portrait (landscape is the same turned): every
    /// Face ID iPhone, home-button iPhones large and medium, and iPads. Apple's list:
    /// https://developer.apple.com/help/app-store-connect/reference/app-preview-specifications
    static let appStoreSizes = [
        CGSize(width: 886, height: 1920),
        CGSize(width: 1080, height: 1920),
        CGSize(width: 750, height: 1334),
        CGSize(width: 1200, height: 1600),
        CGSize(width: 900, height: 1200)
    ]

    public var title: String {
        switch self {
        case .appStorePreview:
            return "App Store Preview"

        case .square:
            return "Square"

        case .widescreen:
            return "16:9"
        }
    }

    /// The name in a list of them: "Outputs: Device Size, App Store".
    public var shortTitle: String {
        switch self {
        case .appStorePreview:
            return "App Store"

        case .square, .widescreen:
            return self.title
        }
    }

    /// The outputs, in the order they're listed, whatever order they were chosen in.
    public static func sorted(outputs: some Collection<VideoOutput>) -> [VideoOutput] {
        return self.allCases.filter { output in
            return outputs.contains(output)
        }
    }

    /// The folder in a take that holds the output's videos.
    public var folderName: String {
        switch self {
        case .appStorePreview:
            return "App Store"

        case .square:
            return "Square"

        case .widescreen:
            return "16x9"
        }
    }

    /// Whether takes on this platform's devices make this output: App Store previews are only for iOS apps.
    public func isMade(platform: DevicePlatform) -> Bool {
        return self != .appStorePreview || platform == .iOS
    }

    /// The output's frame rate, when videos are rendered at this one. 30 is the most App Store Connect takes:
    /// https://developer.apple.com/help/app-store-connect/reference/app-information/app-preview-specifications
    func frameRate(rendering frameRate: Int) -> Int {
        return self == .appStorePreview ? min(frameRate, 30) : frameRate
    }

    /// What to say about a video this long, in seconds, or nil if it's fine: App Store Connect refuses previews that
    /// are too short or too long.
    public func lengthWarning(duration: Double) -> String? {
        if self != .appStorePreview || (15...30).contains(duration) {
            return nil
        }

        // A long one may be meant to be: people cut them down in an editor.
        let advice = duration > 30 ? " If you're going to cut it down, that's fine." : ""
        return String(format: "The App Store preview is %.1f seconds long. App Store Connect only takes previews 15 to 30 seconds long.", duration) + advice
    }

    /// The output's size for a screen of this size, as it's shown (landscape wider than tall), or nil if
    /// there's no such output for the platform: the App Store's are for iOS only.
    public func size(screen: CGSize, platform: DevicePlatform) -> CGSize? {
        guard self.isMade(platform: platform) else {
            return nil
        }

        switch self {
        case .appStorePreview:
            return Self.appStoreSize(screen: screen)

        case .square:
            return CGSize(width: 1080, height: 1080)

        case .widescreen:
            return CGSize(width: 1920, height: 1080)
        }
    }

    /// The accepted size closest in shape to the screen, so the bars are as thin as they can be: 886×1920 for
    /// every Face ID iPhone, 750×1334 for an iPhone SE, 1200×1600 for an iPad. Of two the same shape, the larger
    /// one that isn't bigger than the screen, so nothing is scaled up when it needn't be.
    static func appStoreSize(screen: CGSize) -> CGSize {
        let isLandscape = screen.width > screen.height
        let portrait = isLandscape ? CGSize(width: screen.height, height: screen.width) : screen
        let shape = portrait.width / portrait.height

        let best = self.appStoreSizes.min { first, second in
            let firstDifference = (abs(first.width / first.height - shape) * 1000).rounded()
            let secondDifference = (abs(second.width / second.height - shape) * 1000).rounded()

            if firstDifference != secondDifference {
                return firstDifference < secondDifference
            }

            let firstFits = first.height <= portrait.height
            let secondFits = second.height <= portrait.height

            if firstFits != secondFits {
                return firstFits
            }

            return firstFits ? first.height > second.height : first.height < second.height
        } ?? self.appStoreSizes[0]

        return isLandscape ? CGSize(width: best.height, height: best.width) : best
    }

    /// Where the screen goes in this output at `size`, scaled the same both ways and centered. Letterboxed, it's as
    /// big as fits, and the rest is bars. Filled, it's as small as covers the frame, and what overhangs is cut off.
    func picture(screen: CGSize, in size: CGSize) -> CGRect {
        let fits = min(size.width / screen.width, size.height / screen.height)
        let fills = max(size.width / screen.width, size.height / screen.height)

        // The share of the screen filling would cut off, in the one direction it overhangs.
        let cropped = 1 - fits / fills
        let scale = self == .appStorePreview && cropped < Self.mostCropped ? fills : fits
        let picture = CGSize(width: screen.width * scale, height: screen.height * scale)
        return CGRect(x: (size.width - picture.width) / 2, y: (size.height - picture.height) / 2, width: picture.width, height: picture.height)
    }
}
