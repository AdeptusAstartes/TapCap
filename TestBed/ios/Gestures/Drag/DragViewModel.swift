//
//  DragViewModel.swift
//  TapCap
//
//  Created on 12/16/26.
//

import CoreGraphics
import Observation

@MainActor
@Observable
final class DragViewModel {
    /// Where the card rests, from the board's center, in points.
    private(set) var offset = CGSize.zero

    /// Where the card is during a drag: where it rested plus the drag so far, kept on the board.
    func position(translation: CGSize, limit: CGSize) -> CGSize {
        CGSize(
            width: min(max(self.offset.width + translation.width, -limit.width), limit.width),
            height: min(max(self.offset.height + translation.height, -limit.height), limit.height)
        )
    }

    /// Leaves the card where a finished drag put it.
    func drop(translation: CGSize, limit: CGSize) {
        self.offset = self.position(translation: translation, limit: limit)
    }
}
