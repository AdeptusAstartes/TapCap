//
//  TapViewModel.swift
//  TapCap
//
//  Created on 12/16/26.
//

import Observation

@MainActor
@Observable
final class TapViewModel {
    private(set) var likes = 0

    var likesText: String {
        self.likes == 1 ? "1 like" : "\(self.likes) likes"
    }

    func like() {
        self.likes += 1
    }
}
