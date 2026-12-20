//
//  Checkerboard.swift
//  TapCap
//
//  Created on 12/17/26.
//

import SwiftUI

/// Gray and white squares, the usual sign of transparency.
struct Checkerboard: View {
    private let square: CGFloat = 12

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(white: 0.85)))
            let columns = Int(size.width / self.square) + 1
            let rows = Int(size.height / self.square) + 1

            for row in 0..<rows {
                for column in 0..<columns where (row + column) % 2 == 0 {
                    let rect = CGRect(x: CGFloat(column) * self.square, y: CGFloat(row) * self.square, width: self.square, height: self.square)
                    context.fill(Path(rect), with: .color(Color(white: 0.65)))
                }
            }
        }
    }
}
