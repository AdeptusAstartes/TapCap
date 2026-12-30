//
//  DimmedWhenDisabled.swift
//  TapCap
//
//  Created on 12/30/26.
//

import SwiftUI

/// Dims a list's row while it's disabled, which only buttons do by themselves.
private struct DimmedWhenDisabled: ViewModifier {
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content
            .opacity(self.isEnabled ? 1 : 0.5)
    }
}

extension View {

    /// Dims a list's row while it's disabled.
    func dimmedWhenDisabled() -> some View {
        return self.modifier(DimmedWhenDisabled())
    }
}
