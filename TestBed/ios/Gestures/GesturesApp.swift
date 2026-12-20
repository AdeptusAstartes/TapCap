//
//  GesturesApp.swift
//  TapCap
//
//  Created on 12/16/26.
//

import SwiftUI

@main
struct GesturesApp: App {
    @State private var appearanceViewModel = AppearanceViewModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(self.appearanceViewModel)
                .preferredColorScheme(self.appearanceViewModel.isDark ? .dark : .light)
            #if DEBUG
                .background(TouchLogInstaller())
            #endif
        }
    }
}
