//
//  LightingEffectsButton.swift
//  TapCap
//
//  Created on 12/22/26.
//

import TapCapCore
import SwiftUI

/// The lighting effects that are on, and a popover of checkboxes to change them. It looks like the menus around
/// it, but isn't one: a menu on macOS always closes when something's picked, which hides that several can be on.
struct LightingEffectsButton: View {
    let viewModel: StyleEditorViewModel

    @State private var isChoosing = false

    var body: some View {
        Button {
            self.isChoosing.toggle()
        } label: {
            HStack(spacing: 12) {
                Text(self.viewModel.lightingSummary)
                    .lineLimit(1)

                Image(systemName: "chevron.down")
                    .font(.caption.weight(.bold))
                    .frame(width: 20, height: 20)
                    .background(.quaternary, in: .circle)
            }
            // The menus' text color, and their distance from the row's end.
            .foregroundStyle(Color.primary)
            .padding(.trailing, 4)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(.styleLighting)
        .accessibilityValue(self.viewModel.lightingSummary)
        .popover(isPresented: self.$isChoosing, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(self.viewModel.lightingEffects, id: \.self) { effect in
                    Toggle(self.viewModel.menuTitle(effect: effect), isOn: self.binding(effect: effect))
                }
            }
            .toggleStyle(.checkbox)
            .tint(.raspberry)
            .padding(16)
        }
    }

    private func binding(effect: Effect) -> Binding<Bool> {
        return Binding(
            get: {
                return self.viewModel.isOn(effect: effect)
            },
            set: { on in
                self.viewModel.set(effect: effect, on: on)
            }
        )
    }
}

#Preview("Lighting effects") {
    let app = AppViewModel()

    LightingEffectsButton(viewModel: app.styleEditor)
        .padding(40)
}
