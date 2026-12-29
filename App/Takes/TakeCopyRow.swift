//
//  TakeCopyRow.swift
//  TapCap
//
//  Created on 12/29/26.
//

import SwiftUI

/// A copy of a take, under the original: which copy it is, and the style it was rendered in, which is all that's
/// different about it.
struct TakeCopyRow: View {
    let number: Int

    /// "Disc, Pop · #FF0000 · Ripple", or that it hasn't been rendered. Nil if it isn't known.
    let style: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(.takeCopy(number: self.number))

            TakeStyleLine(style: self.style)
        }
        .padding(.vertical, 2)
    }
}

/// The style a take or a copy was rendered in, the last line of its row.
struct TakeStyleLine: View {
    let style: String?

    var body: some View {
        if let style = self.style {
            Text(style)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
