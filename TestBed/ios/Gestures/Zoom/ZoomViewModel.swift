//
//  ZoomViewModel.swift
//  TapCap
//
//  Created on 12/16/26.
//

import CoreGraphics
import Observation

@MainActor
@Observable
final class ZoomViewModel {
    private static let range: ClosedRange<CGFloat> = 1...4

    /// The zoom level at rest.
    private(set) var scale: CGFloat = 1

    /// The zoom level during a pinch: the resting level times the pinch so far, kept in range.
    func scale(magnification: CGFloat) -> CGFloat {
        min(max(self.scale * magnification, ZoomViewModel.range.lowerBound), ZoomViewModel.range.upperBound)
    }

    /// Keeps the zoom level a finished pinch reached.
    func pinch(magnification: CGFloat) {
        self.scale = self.scale(magnification: magnification)
    }
}
