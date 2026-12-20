//
//  StylePreviewStrip.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import SwiftUI

/// The preview: a stage in the preview's own background color with the gesture repeating in
/// the middle, and a slim bar to pick the gesture and the background. With the gesture off, only
/// the bar shows.
struct StylePreviewStrip: View {
    @Bindable var viewModel: StylePreviewViewModel

    var body: some View {
        VStack(spacing: 0) {
            PaneHeader(title: "Touch Preview", detail: nil)

            if self.viewModel.gesture != .off {
                MetalView(source: self.viewModel)
                    .frame(width: 240, height: 240)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    // Kept inside the panel: by default a color fills the margin macOS leaves along the
                    // inspector's edge too, and black ran into the player's black beside it.
                    .background(self.backdropColor, ignoresSafeAreaEdges: [])
            }

            HStack {
                Picker("Gesture", selection: self.$viewModel.gesture) {
                    ForEach(StylePreviewViewModel.Gesture.allCases, id: \.self) { gesture in
                        Text(gesture.title)
                            .tag(gesture)
                    }
                }
                .pickerStyle(.segmented)
                .controlSize(.small)
                .labelsHidden()
                .fixedSize()
                .help("Repeat a gesture here in the current style, to see your changes as you make them")

                Spacer()

                if self.viewModel.gesture != .off {
                    ForEach(StylePreviewViewModel.Backdrop.allCases, id: \.self) { backdrop in
                        BackdropSwatch(backdrop: backdrop, isSelected: backdrop == self.viewModel.backdrop) {
                            self.viewModel.select(backdrop: backdrop)
                        }
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.bar)
        }
    }

    private var backdropColor: Color {
        switch self.viewModel.backdrop {
        case .black:
            return .black

        case .white:
            return .white
        }
    }
}

/// A round swatch that picks the preview's background.
private struct BackdropSwatch: View {
    let backdrop: StylePreviewViewModel.Backdrop
    let isSelected: Bool
    let select: () -> Void

    var body: some View {
        Button {
            self.select()
        } label: {
            Circle()
                .fill(self.backdrop == .black ? Color.black : Color.white)
                .frame(width: 16, height: 16)
                .overlay {
                    Circle()
                        .strokeBorder(self.isSelected ? Color.accentColor : Color.secondary.opacity(0.6), lineWidth: self.isSelected ? 2 : 1)
                }
                .padding(2)
        }
        .buttonStyle(.plain)
        .help("\(self.backdrop.title) background")
        .accessibilityLabel("\(self.backdrop.title) background")
        .accessibilityAddTraits(self.isSelected ? .isSelected : [])
    }
}
