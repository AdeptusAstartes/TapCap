//
//  EvenSplit.swift
//  TapCap
//
//  Created on 12/20/26.
//

import AppKit
import SwiftUI

extension View {

    /// Splits the split view this is a pane of in half when it appears, so the player opens beside (or under)
    /// the Live Simulator at the same size rather than squeezed to its narrowest, and again each time
    /// `requests` goes up (View ▸ Split Panes Evenly). A double-click on the divider calls `doubleClicked`.
    /// Put it on one of the panes.
    func evenSplit(requests: Int, doubleClicked: @escaping () -> Void) -> some View {
        return self.background(EvenSplitter(requests: requests, doubleClicked: doubleClicked))
    }
}

/// An invisible view that finds the split view it's in and puts its divider in the middle. SwiftUI's
/// `HSplitView` and `VSplitView` don't say where the divider goes, but AppKit's `NSSplitView` underneath does.
private struct EvenSplitter: NSViewRepresentable {
    let requests: Int
    let doubleClicked: () -> Void

    func makeNSView(context: Context) -> SplitterView {
        return SplitterView(requests: self.requests, doubleClicked: self.doubleClicked)
    }

    func updateNSView(_ nsView: SplitterView, context: Context) {
        nsView.update(requests: self.requests)
    }

    final class SplitterView: NSView {
        private var requests: Int
        private let doubleClicked: () -> Void
        private weak var splitView: NSSplitView?
        private var monitor: Any?

        init(requests: Int, doubleClicked: @escaping () -> Void) {
            self.requests = requests
            self.doubleClicked = doubleClicked
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) isn't used")
        }

        func update(requests: Int) {
            if requests != self.requests {
                self.requests = requests
                self.split()
            }
        }

        // Only once it's in a window is it inside the split view.
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()

            if let monitor = self.monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }

            guard self.window != nil else {
                return
            }

            // The split view whose first pane this is in: with the output drawer open, the panes' split view is
            // inside the drawer's, which mustn't be touched.
            var pane: NSView = self
            var ancestor = self.superview

            while let view = ancestor, !(view is NSSplitView) {
                pane = view
                ancestor = view.superview
            }

            guard let splitView = ancestor as? NSSplitView, splitView.arrangedSubviews.first === pane else {
                return
            }

            self.splitView = splitView
            self.watchForDoubleClicks()

            // After the split view has its size, which it gets in the same pass that adds this view.
            DispatchQueue.main.async { [weak self] in
                self?.split()
            }
        }

        private func split() {
            guard let splitView = self.splitView else {
                return
            }

            let length = splitView.isVertical ? splitView.bounds.width : splitView.bounds.height
            let middle = ((length - splitView.dividerThickness) / 2).rounded()

            guard let first = splitView.arrangedSubviews.first, length > 0 else {
                return
            }

            // Moving a divider lays the window out again, which can bring this view back: only move it when it
            // isn't already in the middle, or the two would go on forever.
            let current = splitView.isVertical ? first.frame.width : first.frame.height

            if abs(current - middle) > 1 {
                splitView.setPosition(middle, ofDividerAt: 0)
            }
        }

        /// NSSplitView has no double-click of its own, so clicks in its window are watched for one on the
        /// divider. The click is passed on either way.
        private func watchForDoubleClicks() {
            self.monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
                if event.clickCount == 2, let self, self.isOnDivider(event: event) {
                    self.doubleClicked()
                }

                return event
            }
        }

        private func isOnDivider(event: NSEvent) -> Bool {
            guard let splitView = self.splitView, event.window == splitView.window, let first = splitView.subviews.first else {
                return false
            }

            let point = splitView.convert(event.locationInWindow, from: nil)
            let slack: CGFloat = 3
            let divider = splitView.isVertical
                ? NSRect(x: first.frame.maxX - slack, y: 0, width: splitView.dividerThickness + slack * 2, height: splitView.bounds.height)
                : NSRect(x: 0, y: first.frame.maxY - slack, width: splitView.bounds.width, height: splitView.dividerThickness + slack * 2)
            return divider.contains(point)
        }
    }
}
