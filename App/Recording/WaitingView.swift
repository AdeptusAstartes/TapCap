//
//  WaitingView.swift
//  TapCap
//
//  Created on 12/28/26.
//

import SwiftUI

/// Over the device's screen, darkening it: from when a take or preview is started until its test begins, and while a preview
/// is paused.
struct WaitingView: View {
    let text: String

    /// How dark, from 0 to 1.
    let darkness: Double

    var body: some View {
        Text(self.text)
            .font(.system(size: 28, weight: .semibold))
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.black.opacity(self.darkness))
    }
}

#Preview("Waiting") {
    WaitingView(text: "Starting app-store-preview.yaml…", darkness: 0.7)
        .frame(width: 600, height: 400)
}
