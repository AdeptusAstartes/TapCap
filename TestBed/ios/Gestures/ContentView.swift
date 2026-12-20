//
//  ContentView.swift
//  TapCap
//
//  Created on 12/16/26.
//

import SwiftUI

/// One tab per gesture. The tab titles are what the tests tap, so they must stay the same on both platforms.
struct ContentView: View {
    @State private var tapViewModel = TapViewModel()
    @State private var dragViewModel = DragViewModel()
    @State private var holdViewModel = HoldViewModel()
    @State private var zoomViewModel = ZoomViewModel()

    var body: some View {
        TabView {
            Tab("Tap", systemImage: "hand.tap.fill") {
                TapView(viewModel: self.tapViewModel)
            }

            Tab("Swipe", systemImage: "hand.draw.fill") {
                SwipeView()
            }

            Tab("Drag", systemImage: "hand.point.up.left.fill") {
                DragView(viewModel: self.dragViewModel)
            }

            Tab("Hold", systemImage: "hand.raised.fill") {
                HoldView(viewModel: self.holdViewModel)
            }

            Tab("Zoom", systemImage: "arrow.up.left.and.arrow.down.right") {
                ZoomView(viewModel: self.zoomViewModel)
            }
        }
        .tint(Theme.ink)
    }
}
