//
//  TapView.swift
//  TapCap
//
//  Created on 12/16/26.
//

import SwiftUI

/// A heart button that counts likes. It shrinks while held and bounces on each tap.
struct TapView: View {
    let viewModel: TapViewModel

    var body: some View {
        ScreenLayout(header: ScreenHeader(kicker: "Tap", title: "Tap the heart", hint: "Every tap adds a like.", tint: Theme.tap)) {
            VStack(spacing: 20) {
                Spacer(minLength: 0)

                Button {
                    self.viewModel.like()
                } label: {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 68, weight: .bold))
                        .foregroundStyle(.white)
                        .symbolEffect(.bounce, value: self.viewModel.likes)
                        .frame(width: 168, height: 168)
                        .background(Circle().fill(Theme.tap.gradient))
                        .shadow(color: Theme.tap.opacity(0.35), radius: 24, y: 12)
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityIdentifier("likeButton")

                Text(self.viewModel.likesText)
                    .font(.system(.title2, design: .rounded, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .contentTransition(.numericText())
                    .animation(.snappy, value: self.viewModel.likes)
                    .accessibilityIdentifier("likeCount")

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)
        }
    }
}
