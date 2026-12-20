//
//  HoldView.swift
//  TapCap
//
//  Created on 12/16/26.
//

import SwiftUI

/// A round button whose ring fills while it's held; a long enough hold pins (or unpins) it.
struct HoldView: View {
    let viewModel: HoldViewModel

    var body: some View {
        ScreenLayout(header: ScreenHeader(kicker: "Hold", title: "Hold to pin", hint: "Keep your finger down until the ring fills.", tint: Theme.hold)) {
            VStack(spacing: 20) {
                Spacer(minLength: 0)

                ZStack {
                    Circle()
                        .stroke(Theme.hold.opacity(0.18), lineWidth: 10)

                    Circle()
                        .trim(from: 0, to: self.viewModel.isPressing ? 1 : 0)
                        .stroke(Theme.hold, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(self.viewModel.isPressing ? .linear(duration: HoldViewModel.holdDuration) : .easeOut(duration: 0.2), value: self.viewModel.isPressing)

                    Circle()
                        .fill(self.viewModel.isPinned ? AnyShapeStyle(Theme.hold.gradient) : AnyShapeStyle(Theme.surface))
                        .padding(18)
                        .shadow(color: Theme.hold.opacity(0.3), radius: 18, y: 8)

                    Image(systemName: self.viewModel.isPinned ? "pin.fill" : "pin")
                        .font(.system(size: 56, weight: .semibold))
                        .foregroundStyle(self.viewModel.isPinned ? .white : Theme.hold)
                        .contentTransition(.symbolEffect(.replace))
                }
                .frame(width: 184, height: 184)
                .scaleEffect(self.viewModel.isPressing ? 0.94 : 1)
                .animation(.spring(response: 0.3, dampingFraction: 0.6), value: self.viewModel.isPressing)
                .animation(.spring(response: 0.35, dampingFraction: 0.55), value: self.viewModel.viewState)
                .contentShape(Circle())
                .onLongPressGesture(minimumDuration: HoldViewModel.holdDuration, maximumDistance: 40) {
                    self.viewModel.toggle()
                } onPressingChanged: { pressing in
                    self.viewModel.setPressing(pressing: pressing)
                }
                .accessibilityElement()
                .accessibilityLabel(self.viewModel.stateText)
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("holdButton")

                Text(self.viewModel.stateText)
                    .font(.system(.title2, design: .rounded, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .contentTransition(.opacity)
                    .accessibilityIdentifier("holdState")

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)
        }
    }
}
