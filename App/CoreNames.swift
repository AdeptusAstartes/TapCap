//
//  CoreNames.swift
//  TapCap
//
//  Created on 12/21/26.
//

import TapCapCore
import Foundation

/// The names TapCapCore gives styles, presets, effects, their settings and a take's videos, in the person's
/// language. The CLI shares them, so they stay in English there and are looked up here, in `CoreNames.xcstrings`,
/// by that English. A name that isn't in it shows as it is.
extension LocalizedStringResource {
    static func core(name: String) -> LocalizedStringResource {
        return LocalizedStringResource(String.LocalizationValue(name), table: "CoreNames")
    }
}

extension IndicatorKind {
    var localizedTitle: String {
        return String(localized: .core(name: self.title))
    }
}

extension Effect {
    var localizedTitle: String {
        return String(localized: .core(name: self.title))
    }
}
