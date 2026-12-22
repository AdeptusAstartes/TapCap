//
//  BrandFont.swift
//  TapCap
//
//  Created on 12/21/26.
//

import SwiftUI

/// TapCap's own typeface, Saira Semi Condensed, for the titles of empty screens and of the setup sheet.
/// Everything else (buttons, the sidebar, settings, text) is in the system's font.
/// The files are in `App/Fonts/`, and `ATSApplicationFontsPath` in Info.plist loads them.
extension Font {

    /// An empty screen's title.
    static let brandTitle = Font.custom("SairaSemiCondensed-Bold", size: 24, relativeTo: .title)

    /// A smaller title, under or beside one of those: a card's, or a sheet's.
    static let brandHeadline = Font.custom("SairaSemiCondensed-Bold", size: 18, relativeTo: .title3)
}
