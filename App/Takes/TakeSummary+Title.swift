//
//  TakeSummary+Title.swift
//  TapCap
//
//  Created on 12/29/26.
//

import TapCapCore
import Foundation

extension TakeSummary {

    /// When it was recorded, and which copy it is: "Dec 16, 2026 at 10:35:26 AM", or for a copy, "… · Copy 1".
    var title: String {
        let date = self.recordingStart.formatted(date: .abbreviated, time: .standard)

        guard let copyNumber = self.copyNumber else {
            return date
        }

        return "\(date) · \(String(localized: .takeCopy(number: copyNumber)))"
    }
}
