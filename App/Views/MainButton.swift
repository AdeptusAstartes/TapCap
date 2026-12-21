//
//  MainButton.swift
//  TapCap
//
//  Created on 12/21/26.
//

import SwiftUI

/// The look of the main button in a sheet or on a card: filled, in grey. In the accent color, as macOS draws it
/// otherwise, it looks like it deletes something.
private struct MainButton: ViewModifier {
    func body(content: Content) -> some View {
        content
            .buttonStyle(.borderedProminent)
            // Dark enough for the button's white title.
            .tint(Color(white: 0.36))
    }
}

extension View {

    /// Fills a button in grey, as the main one where it's shown.
    func mainButton() -> some View {
        return self.modifier(MainButton())
    }
}

#Preview("Main button") {
    HStack {
        Button("Cancel") {
        }

        Button("Save") {
        }
        .mainButton()

        Button("Save") {
        }
        .mainButton()
        .disabled(true)
    }
    .padding(40)
}
