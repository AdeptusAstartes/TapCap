//
//  GesturesApp.swift
//  Adept
//
//  Created on 12/16/26.
//

import SwiftUI

@main
struct GesturesApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(.light)
            #if DEBUG
                .background(TouchLogInstaller())
            #endif
        }
    }
}
