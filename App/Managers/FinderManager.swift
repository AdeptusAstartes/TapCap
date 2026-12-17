//
//  FinderManager.swift
//  Adept
//
//  Created on 12/17/26.
//

import AppKit

/// Hands files to the rest of the Mac: the Finder, their default apps and the pasteboard. Not a
/// singleton: it keeps no state.
@MainActor
final class FinderManager {

    /// Shows a file or folder in the Finder, selected.
    func show(url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    /// Opens a file in its default app.
    func open(url: URL) {
        NSWorkspace.shared.open(url)
    }

    func copyPath(of url: URL) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url.path, forType: .string)
    }
}
