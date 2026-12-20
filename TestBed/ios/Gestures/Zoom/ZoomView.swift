//
//  ZoomView.swift
//  TapCap
//
//  Created on 12/16/26.
//

import SwiftUI

/// A drawn picture to pinch in and out of, with the zoom level on top.
struct ZoomView: View {
    @GestureState private var magnification: CGFloat = 1

    let viewModel: ZoomViewModel

    var body: some View {
        ScreenLayout(header: ScreenHeader(kicker: "Zoom", title: "Pinch the picture", hint: "Spread two fingers to zoom in.", tint: Theme.zoom)) {
            let scale = self.viewModel.scale(magnification: self.magnification)

            ZStack(alignment: .topTrailing) {
                SunsetPicture()
                    .scaleEffect(scale)
                    .animation(.spring(response: 0.3, dampingFraction: 0.8), value: self.magnification == 1)

                Text(String(format: "%.1f×", scale))
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Theme.surface.opacity(0.85)))
                    .padding(14)
                    .accessibilityIdentifier("zoomScale")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 28))
            .contentShape(RoundedRectangle(cornerRadius: 28))
            .gesture(
                MagnifyGesture()
                    .updating(self.$magnification) { value, state, transaction in
                        state = value.magnification
                    }
                    .onEnded { value in
                        self.viewModel.pinch(magnification: value.magnification)
                    }
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Picture")
            .accessibilityIdentifier("zoomPicture")
        }
    }
}
