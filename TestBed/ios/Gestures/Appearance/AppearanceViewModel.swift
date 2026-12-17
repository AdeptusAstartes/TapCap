//
//  AppearanceViewModel.swift
//  Adept
//
//  Created on 12/17/26.
//

import Observation

/// Whether the app is dark or light. It always starts dark, whatever the simulator is set to, because
/// Adept starts the app and can't choose the simulator's appearance.
@MainActor
@Observable
final class AppearanceViewModel {
    private(set) var isDark = true

    func toggle() {
        self.isDark.toggle()
    }
}
