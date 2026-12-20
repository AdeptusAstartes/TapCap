//
//  DragView.swift
//  TapCap
//
//  Created on 12/16/26.
//

import SwiftUI

/// A card that follows the finger around a dotted board and stays where it's dropped.
struct DragView: View {
    private static let cardSize = CGSize(width: 150, height: 104)

    @GestureState private var translation = CGSize.zero

    let viewModel: DragViewModel

    var body: some View {
        ScreenLayout(header: ScreenHeader(kicker: "Drag", title: "Drag the card", hint: "It stays where you let go.", tint: Theme.drag)) {
            GeometryReader { proxy in
                let limit = CGSize(
                    width: max(0, (proxy.size.width - DragView.cardSize.width) / 2 - 12),
                    height: max(0, (proxy.size.height - DragView.cardSize.height) / 2 - 12)
                )
                let position = self.viewModel.position(translation: self.translation, limit: limit)
                let isDragging = self.translation != .zero

                ZStack {
                    DotGrid()

                    VStack {
                        Spacer()

                        Text("x \(Int(position.width))  ·  y \(Int(position.height))")
                            .font(.system(.footnote, design: .monospaced, weight: .medium))
                            .foregroundStyle(Theme.secondaryInk)
                            .padding(.bottom, 12)
                    }

                    self.card
                        .scaleEffect(isDragging ? 1.06 : 1)
                        .shadow(color: Theme.drag.opacity(isDragging ? 0.45 : 0.3), radius: isDragging ? 26 : 14, y: 10)
                        .offset(position)
                        .animation(.spring(response: 0.3, dampingFraction: 0.75), value: isDragging)
                        .gesture(
                            DragGesture()
                                .updating(self.$translation) { value, state, transaction in
                                    state = value.translation
                                }
                                .onEnded { value in
                                    self.viewModel.drop(translation: value.translation, limit: limit)
                                }
                        )
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
            }
            .background(RoundedRectangle(cornerRadius: 28).fill(Theme.surface))
            .clipShape(RoundedRectangle(cornerRadius: 28))
        }
    }

    private var card: some View {
        VStack(spacing: 8) {
            Image(systemName: "hand.point.up.left.fill")
                .font(.system(size: 30, weight: .semibold))

            Text("Drag me")
                .font(.system(.headline, design: .rounded))
        }
        .foregroundStyle(.white)
        .frame(width: DragView.cardSize.width, height: DragView.cardSize.height)
        .background(RoundedRectangle(cornerRadius: 22).fill(Theme.drag.gradient))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("dragCard")
    }
}
