//
//  SegmentedControl.swift
//  TapCap
//
//  Created on 12/20/26.
//

import AppKit
import SwiftUI

/// A small segmented control whose segments can be disabled one by one, which SwiftUI's segmented picker
/// can't do on the Mac (it ignores `disabled` on a single segment). AppKit's control can.
struct SegmentedControl<Value: Hashable>: NSViewRepresentable {
    let segments: [(value: Value, title: String, isEnabled: Bool)]
    let selection: Value
    let select: (Value) -> Void

    func makeCoordinator() -> Coordinator {
        return Coordinator(control: self)
    }

    func makeNSView(context: Context) -> NSSegmentedControl {
        let control = NSSegmentedControl(labels: self.segments.map(\.title), trackingMode: .selectOne,
                                         target: context.coordinator, action: #selector(Coordinator.changed(sender:)))
        control.controlSize = .small
        control.font = .systemFont(ofSize: NSFont.systemFontSize(for: .small))
        return control
    }

    func updateNSView(_ control: NSSegmentedControl, context: Context) {
        context.coordinator.control = self

        for (index, segment) in self.segments.enumerated() {
            control.setLabel(segment.title, forSegment: index)
            control.setEnabled(segment.isEnabled, forSegment: index)
        }

        control.selectedSegment = self.segments.firstIndex { segment in
            return segment.value == self.selection
        } ?? -1
    }

    @MainActor
    final class Coordinator: NSObject {
        var control: SegmentedControl

        init(control: SegmentedControl) {
            self.control = control
        }

        @objc func changed(sender: NSSegmentedControl) {
            guard self.control.segments.indices.contains(sender.selectedSegment) else {
                return
            }

            self.control.select(self.control.segments[sender.selectedSegment].value)
        }
    }
}
