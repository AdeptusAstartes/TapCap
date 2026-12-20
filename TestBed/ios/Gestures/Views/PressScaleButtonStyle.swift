//
//  PressScaleButtonStyle.swift
//  TapCap
//
//  Created on 12/16/26.
//

import SwiftUI

/// Shrinks a button while it's held, so a touch shows up on screen the moment it lands.
struct PressScaleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}
