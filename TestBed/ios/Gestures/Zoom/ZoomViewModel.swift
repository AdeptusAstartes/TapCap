//
//  ZoomViewModel.swift
//  TapCap
//
//  Created on 12/16/26.
//

import CoreGraphics
import Foundation
import Observation

@MainActor
@Observable
final class ZoomViewModel {
    private static let range: ClosedRange<CGFloat> = 1...4

    let title: String
    let hint: String

    /// The zoom level at rest.
    private(set) var scale: CGFloat = 1

    init() {
        // Launched with `-websiteTitles YES`, only to record the website's videos, which tap this picture to show effects.
        let isForWebsite = UserDefaults.standard.bool(forKey: "websiteTitles")
        self.title = isForWebsite ? "Tap the picture" : "Pinch the picture"
        self.hint = isForWebsite ? "Watch what it does." : "Spread two fingers to zoom in."
    }

    /// The zoom level during a pinch: the resting level times the pinch so far, kept in range.
    func scale(magnification: CGFloat) -> CGFloat {
        min(max(self.scale * magnification, ZoomViewModel.range.lowerBound), ZoomViewModel.range.upperBound)
    }

    /// Keeps the zoom level a finished pinch reached.
    func pinch(magnification: CGFloat) {
        self.scale = self.scale(magnification: magnification)
    }
}
