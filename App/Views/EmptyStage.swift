//
//  EmptyStage.swift
//  TapCap
//
//  Created on 12/21/26.
//

import SwiftUI

/// What a pane of the center shows when it has nothing to show: a symbol, a title, and what to do about it.
struct EmptyStage: View {
    let title: LocalizedStringResource
    let systemImage: String
    let message: LocalizedStringResource

    var body: some View {
        ContentUnavailableView {
            Label {
                Text(self.title)
                    .font(.brandTitle)
            } icon: {
                Image(systemName: self.systemImage)
            }
        } description: {
            Text(self.message)
        }
        // It only takes the room it needs; the center has to be filled, or it shrinks to fit it.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            StageBackground()
        }
    }
}

#Preview("Empty stage") {
    EmptyStage(title: .centerNoTakeTitle, systemImage: "film", message: .centerNoTakeRendered)
        .frame(width: 600, height: 400)
}
