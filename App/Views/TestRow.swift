//
//  TestRow.swift
//  TapCap
//
//  Created on 12/17/26.
//

import SwiftUI

/// A Maestro flow or a UI test, in the sidebar. Clicking it opens it.
struct TestRow: View {
    let name: String
    let isOpen: Bool
    let open: () -> Void

    var body: some View {
        Button {
            self.open()
        } label: {
            Label {
                Text(self.name)
            } icon: {
                Image(systemName: self.isOpen ? "play.rectangle.fill" : "play.rectangle")
                    .foregroundStyle(.raspberry)
            }
                .fontWeight(self.isOpen ? .semibold : .regular)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
