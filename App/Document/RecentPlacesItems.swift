//
//  RecentPlacesItems.swift
//  TapCap
//
//  Created on 12/17/26.
//

import SwiftUI

/// The recent places, for File ▸ Open Recent.
struct RecentPlacesItems: View {
    let documentViewModel: DocumentViewModel

    var body: some View {
        if !self.documentViewModel.recentPlaces.isEmpty {
            ForEach(self.documentViewModel.recentPlaces, id: \.self) { place in
                Button(place.lastPathComponent) {
                    self.documentViewModel.open(url: place)
                }
            }

            Divider()

            Button(.menuClearRecents) {
                self.documentViewModel.clearRecentPlaces()
            }
        }
    }
}
