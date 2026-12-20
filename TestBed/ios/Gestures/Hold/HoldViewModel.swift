//
//  HoldViewModel.swift
//  TapCap
//
//  Created on 12/16/26.
//

import Observation

@MainActor
@Observable
final class HoldViewModel {
    enum ViewState: Equatable {
        case unpinned
        case pinned
    }

    /// How long a press must last to pin or unpin, in seconds.
    static let holdDuration = 0.8

    private(set) var viewState = ViewState.unpinned
    private(set) var isPressing = false

    var isPinned: Bool {
        self.viewState == .pinned
    }

    var stateText: String {
        self.isPinned ? "Pinned" : "Not pinned"
    }

    func setPressing(pressing: Bool) {
        self.isPressing = pressing
    }

    func toggle() {
        self.viewState = self.isPinned ? .unpinned : .pinned
    }
}
