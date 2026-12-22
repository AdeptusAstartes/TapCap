//
//  VideoOutputTests.swift
//  TapCap
//
//  Created on 12/18/26.
//

import CoreGraphics
import Testing
@testable import TapCapCore

struct VideoOutputTests {

    // Screen sizes from Xcode's device definitions (capabilities.plist).
    @Test func appStoreSizeFollowsTheScreensShape() {
        let preview = VideoOutput.appStorePreview

        // Every Face ID iPhone, Pro or Pro Max, gets the same size.
        #expect(preview.size(screen: CGSize(width: 1206, height: 2622), platform: .iOS) == CGSize(width: 886, height: 1920))
        #expect(preview.size(screen: CGSize(width: 1320, height: 2868), platform: .iOS) == CGSize(width: 886, height: 1920))

        // A home-button iPhone's own size: 750×1334 is accepted, so nothing is scaled.
        #expect(preview.size(screen: CGSize(width: 750, height: 1334), platform: .iOS) == CGSize(width: 750, height: 1334))

        // An iPad: of the two accepted sizes its shape, the larger one.
        #expect(preview.size(screen: CGSize(width: 2064, height: 2752), platform: .iOS) == CGSize(width: 1200, height: 1600))

        // Landscape is the same size turned.
        #expect(preview.size(screen: CGSize(width: 2622, height: 1206), platform: .iOS) == CGSize(width: 1920, height: 886))
    }

    @Test func appStorePreviewsAreForIOSOnly() {
        for output in VideoOutput.allCases {
            #expect(output.isMade(platform: .iOS))
            #expect(output.isMade(platform: .android) == (output != .appStorePreview))
        }

        #expect(VideoOutput.appStorePreview.size(screen: CGSize(width: 1280, height: 2856), platform: .android) == nil)
        #expect(VideoOutput.square.size(screen: CGSize(width: 1280, height: 2856), platform: .android) == CGSize(width: 1080, height: 1080))
    }

    // Square and 16:9 show the whole screen, centered, in its own shape: nothing is cut or stretched.
    @Test func squareAndWidescreenAreLetterboxed() {
        let screen = CGSize(width: 1206, height: 2622)
        let wide = VideoOutput.widescreen.picture(screen: screen, in: CGSize(width: 1920, height: 1080))
        #expect(wide.height == 1080)
        #expect(abs(wide.midX - 960) < 0.001)
        #expect(abs(wide.width / wide.height - screen.width / screen.height) < 0.0001)
    }

    // Like iMovie: an iPhone's screen is a little narrower than its preview, so it's scaled evenly to cover the
    // frame, and a few pixels come off the top and bottom.
    @Test func anIPhonesPreviewIsFilled() {
        let screen = CGSize(width: 1320, height: 2868)
        let preview = VideoOutput.appStorePreview.picture(screen: screen, in: CGSize(width: 886, height: 1920))
        #expect(abs(preview.width - 886) < 0.001)
        #expect(preview.height > 1920 && preview.height < 1930)
        #expect(abs(preview.midY - 960) < 0.001)
        #expect(abs(preview.width / preview.height - screen.width / screen.height) < 0.0001)
    }

    // Like iMovie: filling an 11-inch iPad's preview would cut 8% of its screen, so it's letterboxed instead.
    @Test func anIPadFarFromItsPreviewsShapeIsLetterboxed() {
        let preview = VideoOutput.appStorePreview.picture(screen: CGSize(width: 1668, height: 2420), in: CGSize(width: 1200, height: 1600))
        #expect(abs(preview.height - 1600) < 0.001)
        #expect(preview.width < 1200)
        #expect(abs(preview.midX - 600) < 0.001)
    }

    @Test func outputsAreListedInOrder() {
        #expect(VideoOutput.sorted(outputs: [.widescreen, .appStorePreview]) == [.appStorePreview, .widescreen])
    }
}
