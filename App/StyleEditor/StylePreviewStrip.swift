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
            HStack {
                Text(.touchPreviewTitle)

                Spacer()

                if self.viewModel.gesture != .off {
                    PauseButton(viewModel: self.viewModel)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(height: 26)
            .padding(.horizontal, 12)

            if self.viewModel.gesture != .off {
                MetalView(source: self.viewModel)
                    .frame(width: 240, height: 240)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    // Kept to the stage itself: by default a color also fills the safe area around it, such as
                    // under the toolbar.
                    .background(self.backdropColor, ignoresSafeAreaEdges: [])
            }

            HStack {
                Picker(.touchPreviewGesture, selection: self.$viewModel.gesture) {
                    ForEach(StylePreviewViewModel.Gesture.allCases, id: \.self) { gesture in
                        Text(gesture.title)
                            .tag(gesture)
                    }
                }
                .switcherStyle()
                .controlSize(.small)
                .labelsHidden()
                .fixedSize()
                .help(.touchPreviewGestureHelp)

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

/// Freezes the gesture where it is, or plays it again.
private struct PauseButton: View {
    let viewModel: StylePreviewViewModel

    var body: some View {
        Button {
            self.viewModel.togglePause()
        } label: {
            Image(systemName: self.viewModel.isPaused ? "play.fill" : "pause.fill")
                .frame(width: 20, height: 26)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(self.title)
        .accessibilityLabel(self.title)
    }

    private var title: LocalizedStringResource {
        return self.viewModel.isPaused ? .touchPreviewPlay : .touchPreviewPause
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
                        .strokeBorder(self.isSelected ? Color.raspberry : Color.secondary.opacity(0.6), lineWidth: self.isSelected ? 2 : 1)
                }
                .padding(2)
        }
        .buttonStyle(.plain)
        .help(self.backdrop.title)
        .accessibilityLabel(self.backdrop.title)
        .accessibilityAddTraits(self.isSelected ? .isSelected : [])
    }
}
