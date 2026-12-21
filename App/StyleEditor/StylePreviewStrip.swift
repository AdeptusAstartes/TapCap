//
//  StylePreviewStrip.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import SwiftUI

/// The preview, showing the sample or the selected take (picked under its title). The sample: a stage in the
/// preview's own background color with the gesture repeating in the middle, and a slim bar to pick the gesture
/// and the background; with the gesture off, only the bar shows. The take: `TakePreviewView`, which can pop
/// out into its own window.
struct StylePreviewStrip: View {
    @Bindable var viewModel: StylePreviewViewModel
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow

    var body: some View {
        VStack(spacing: 0) {
            PaneHeader(title: "Touch Preview", detail: nil)

            // Take is disabled with no take selected.
            SegmentedControl(segments: [
                (value: StylePreviewViewModel.Source.sample, title: StylePreviewViewModel.Source.sample.title, isEnabled: true),
                (value: StylePreviewViewModel.Source.take, title: StylePreviewViewModel.Source.take.title, isEnabled: self.viewModel.canShowTake)
            ], selection: self.viewModel.source) { source in
                self.viewModel.select(source: source)
            }
            .fixedSize()
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .help("The sample gesture, or the selected take with its own touches, in the current style")

            switch self.viewModel.source {
            case .sample:
                self.sample

            case .take:
                TakePreviewView(viewModel: self.viewModel.takePreview) {
                    self.viewModel.popOutTake()
                    self.openWindow(id: TakePreviewWindow.windowID)
                }
                .frame(height: 320)
            }
        }
        // The take shows in one place: picking Take while it's in its window brings it back here.
        .onChange(of: self.viewModel.source) { oldSource, source in
            if source == .take && self.viewModel.takePreview.isInWindow {
                self.dismissWindow(id: TakePreviewWindow.windowID)
            }
        }
    }

    @ViewBuilder
    private var sample: some View {
        VStack(spacing: 0) {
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
