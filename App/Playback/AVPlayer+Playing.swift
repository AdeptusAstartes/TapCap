//
//  AVPlayer+Playing.swift
//  TapCap
//
//  Created on 12/23/26.
//

import AVFoundation

extension AVPlayer {

    /// Plays from where it is, or from the start if it had reached the end.
    func playFromStartIfEnded() {
        if let item = self.currentItem, item.duration.isNumeric, self.currentTime() >= item.duration {
            self.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
        }

        self.play()
    }
}
