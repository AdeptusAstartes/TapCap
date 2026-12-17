//
//  SplitPosition.swift
//  Adept
//
//  Created on 12/17/26.
//

import AppKit
import SwiftUI

extension View {

    /// Remembers where the divider of the split view this is a pane of was dragged to, between
    /// launches. Put it on one of the panes.
    func rememberedSplitPosition(name: String) -> some View {
        return self.modifier(RememberedSplitPosition(name: name))
    }
}

/// SwiftUI's `HSplitView` and `VSplitView` forget their divider, but AppKit's `NSSplitView` underneath
/// saves it once it has a name to save it under.
private struct RememberedSplitPosition: ViewModifier {
    let name: String

    func body(content: Content) -> some View {
        content
            .background(SplitViewFinder(name: self.name))
    }
}

/// An invisible view that names the split view it's in.
private struct SplitViewFinder: NSViewRepresentable {
    let name: String

    func makeNSView(context: Context) -> FinderView {
        return FinderView(name: self.name)
    }

    func updateNSView(_ nsView: FinderView, context: Context) {
    }

    final class FinderView: NSView {
        private let name: String

        init(name: String) {
            self.name = name
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) isn't used")
        }

        // Only once it's in a window is it inside the split view.
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()

            guard self.window != nil else {
                return
            }

            var ancestor = self.superview

            while let view = ancestor, !(view is NSSplitView) {
                ancestor = view.superview
            }

            (ancestor as? NSSplitView)?.autosaveName = self.name
        }
    }
}
