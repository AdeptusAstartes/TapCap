//
//  DotGrid.swift
//  Adept
//
//  Created on 12/16/26.
//

import SwiftUI

/// The board's dot pattern.
struct DotGrid: View {
    var body: some View {
        Canvas { context, size in
            let spacing: CGFloat = 22
            var y = spacing / 2
            while y < size.height {
                var x = spacing / 2
                while x < size.width {
                    context.fill(Path(ellipseIn: CGRect(x: x - 1.5, y: y - 1.5, width: 3, height: 3)), with: .color(Theme.drag.opacity(0.18)))
                    x += spacing
                }

                y += spacing
            }
        }
    }
}
