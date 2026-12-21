//
//  SwitcherStyle.swift
//  TapCap
//
//  Created on 12/21/26.
//

import SwiftUI

/// The look of a row of options with one picked, whose selected option is grey. macOS draws a segmented picker's
/// in the Mac's accent color, usually blue, and ignores a tint.
private struct SwitcherStyle: ViewModifier {
    func body(content: Content) -> some View {
        // .tabs is from macOS 27.
        if #available(macOS 27, *) {
            content.pickerStyle(.tabs)
        } else {
            content.pickerStyle(.segmented)
        }
    }
}

extension View {

    /// Shows a picker as a row of options, the selected one in grey.
    func switcherStyle() -> some View {
        return self.modifier(SwitcherStyle())
    }
}
