//
//  AppearanceButton.swift
//  TapCap
//
//  Created on 12/17/26.
//

import SwiftUI

/// Switches the app between dark and light.
struct AppearanceButton: View {
    @Environment(AppearanceViewModel.self) private var viewModel

    var body: some View {
        Button {
            self.viewModel.toggle()
        } label: {
            Image(systemName: self.viewModel.isDark ? "sun.max.fill" : "moon.fill")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.secondaryInk)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Theme.surface))
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityLabel(self.viewModel.isDark ? "Light mode" : "Dark mode")
        .accessibilityIdentifier("appearanceButton")
    }
}
