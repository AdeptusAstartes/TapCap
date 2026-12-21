//
//  HelpButton.swift
//  TapCap
//
//  Created on 12/17/26.
//

import SwiftUI

/// A question mark beside a setting's label, which explains the setting in a popover.
struct HelpButton<Explanation: View>: View {
    let help: LocalizedStringResource
    @ViewBuilder let explanation: Explanation
    @State private var isShowing = false

    var body: some View {
        Button {
            self.isShowing = true
        } label: {
            Image(systemName: "questionmark.circle")
        }
        .buttonStyle(.borderless)
        .help(self.help)
        .popover(isPresented: self.$isShowing, arrowEdge: .trailing) {
            self.explanation
        }
    }

    init(help: LocalizedStringResource, @ViewBuilder explanation: () -> Explanation) {
        self.help = help
        self.explanation = explanation()
    }
}
