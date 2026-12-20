//
//  ResizeHandle.swift
//  TapCap
//
//  Created on 12/20/26.
//

import AppKit
import SwiftUI

/// The output drawer's top edge: drag it to make the drawer taller or shorter. It shows the up-and-down
/// resize pointer while the mouse is over it.
struct ResizeHandle: View {
    let layoutViewModel: CenterLayoutViewModel

    // The drawer's height when the drag began.
    @State private var startHeight: Double?

    var body: some View {
        Color.clear
            .frame(height: 6)
            .contentShape(Rectangle())
            .onHover { inside in
                if inside {
                    NSCursor.resizeUpDown.push()
                } else {
                    NSCursor.pop()
                }
            }
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { drag in
                        let start = self.startHeight ?? self.layoutViewModel.outputHeight
                        self.startHeight = start

                        // Dragging up makes the drawer taller.
                        self.layoutViewModel.resizeOutput(to: start - drag.translation.height)
                    }
                    .onEnded { drag in
                        self.startHeight = nil
                    }
            )
    }
}
