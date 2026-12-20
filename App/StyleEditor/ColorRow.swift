//
//  ColorRow.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import ColorSelector
import SwiftUI

/// The color: a button showing it, which opens a popover (ColorSelector) with a full picker
/// (saturation and brightness, hue, an eyedropper), our swatches, and the exact hex value at the
/// bottom, which can be typed. Everything stays in the popover; nothing opens the system color
/// panel's separate window.
struct ColorRow: View {
    @Bindable var viewModel: StyleEditorViewModel

    var body: some View {
        // `footer:` named: ColorSelector also has an initializer whose trailing closure is a
        // label shown in the row, not in the popover.
        LabeledContent {
            ColorSelector(nsColor: self.$viewModel.pickerColor, arrowEdge: .bottom, footer: {
                HexField(viewModel: self.viewModel)
            })
            .showsAlpha(true)
            .pickerSize(.constant(CGSize(width: 200, height: 360)))
            .environment(\.swatchColors, Self.swatches)
        } label: {
            MarkedTitle(title: "Color", isMarked: self.viewModel.differences.colorDiffers) {
                self.viewModel.reset(setting: \.color)
            }
        }
    }

    /// Our swatches, from their exact hex values.
    private static let swatches: [NSColor] = StyleEditorViewModel.swatches.map { swatch in
        let rgb = RGBColor(hex: swatch.hex) ?? .white
        return NSColor(srgbRed: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1)
    }
}

/// The color's exact hex value, which can be typed ("#FF3B30" or "ff3b30").
private struct HexField: View {
    let viewModel: StyleEditorViewModel

    @State private var typed = ""
    @FocusState private var isTyping: Bool

    var body: some View {
        HStack {
            Text("Hex")
                .foregroundStyle(.secondary)

            TextField("Hex", text: self.$typed, prompt: Text("#RRGGBBAA"))
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .font(.body.monospaced())
                .focused(self.$isTyping)
                .onSubmit {
                    self.commit()
                }

            Text(self.viewModel.opacityText)
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .help("Opacity: set it with the slider above, or as the last two hex digits.")
        }
        .onAppear {
            self.typed = self.viewModel.hexColor
        }
        // The picker or a swatch changed the color: show its hex, even if the field has focus
        // (in a popover it can have focus without anyone typing).
        .onChange(of: self.viewModel.hexColor) { oldHex, hex in
            self.typed = hex
        }
        .onChange(of: self.isTyping) { wasTyping, typing in
            if !typing {
                self.commit()
            }
        }
    }

    /// Applies what was typed, or puts the real value back if it isn't a hex color.
    private func commit() {
        self.viewModel.setColor(hex: self.typed)
        self.typed = self.viewModel.hexColor
    }
}
