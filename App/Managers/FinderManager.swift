//
//  FinderManager.swift
//  TapCap
//
//  Created on 12/17/26.
//

import AppKit
import UniformTypeIdentifiers

/// Hands files to the rest of the Mac: the Finder, their default apps, and the pasteboard, and asks
/// where to put them with the standard panels. Not a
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

    /// Asks where to save a file, starting from `url`. Nil if the person cancels.
    ///
    /// - Parameter prompt: the panel's button.
    func chooseFile(startingAt url: URL, message: LocalizedStringResource, prompt: LocalizedStringResource = .commonChoose) -> URL? {
        let panel = NSSavePanel()
        panel.message = String(localized: message)
        panel.prompt = String(localized: prompt)
        panel.nameFieldStringValue = url.lastPathComponent
        panel.directoryURL = Self.nearestFolder(to: url)
        panel.isExtensionHidden = false
        return panel.runModal() == .OK ? panel.url : nil
    }

    /// Asks for files with one ending. None if the person cancels.
    func chooseFiles(fileExtension: String, message: LocalizedStringResource, prompt: LocalizedStringResource) -> [URL] {
        let panel = NSOpenPanel()
        panel.message = String(localized: message)
        panel.prompt = String(localized: prompt)
        panel.allowsMultipleSelection = true

        if let type = UTType(filenameExtension: fileExtension) {
            panel.allowedContentTypes = [type]
        }

        return panel.runModal() == .OK ? panel.urls : []
    }

    /// Asks for a command-line program. Nil if the person cancels.
    func chooseProgram(startingAt url: URL, message: LocalizedStringResource) -> URL? {
        let panel = NSOpenPanel()
        panel.message = String(localized: message)
        panel.prompt = String(localized: .commonChoose)
        panel.directoryURL = Self.nearestFolder(to: url)

        // They're often in hidden folders, such as ~/.maestro.
        panel.showsHiddenFiles = true

        // Homebrew's are links, to a folder named for the version, which is gone after an update.
        panel.resolvesAliases = false
        return panel.runModal() == .OK ? panel.url : nil
    }

    /// Asks for a folder, which can be made in the panel. Nil if the person cancels.
    ///
    /// - Parameter showsHiddenFiles: for folders that are often in hidden ones, such as ~/Library.
    func chooseFolder(startingAt url: URL, message: LocalizedStringResource, showsHiddenFiles: Bool = false) -> URL? {
        let panel = NSOpenPanel()
        panel.message = String(localized: message)
        panel.prompt = String(localized: .commonChoose)
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.showsHiddenFiles = showsHiddenFiles
        panel.directoryURL = Self.nearestFolder(to: url)
        return panel.runModal() == .OK ? panel.url : nil
    }

    /// The innermost folder around something that exists already: panels can't start in one that doesn't.
    private static func nearestFolder(to url: URL) -> URL {
        var folder = url.deletingLastPathComponent()

        while !FileManager.default.fileExists(atPath: folder.path) && folder.path != "/" {
            folder = folder.deletingLastPathComponent()
        }

        return folder
    }

    /// Copies a folder beside itself, named as the Finder would: "… copy", then "… copy 2". Not on the main thread: on
    /// a disk that can't share the files' contents between copies, a take's videos take a while.
    ///
    /// - Returns: the copy.
    @concurrent
    nonisolated func duplicate(folder: URL) async throws -> URL {
        let name = folder.lastPathComponent
        let original = name.range(of: " copy").map { range in
            return String(name[..<range.lowerBound])
        } ?? name

        var copy = folder.deletingLastPathComponent().appendingPathComponent("\(original) copy")
        var number = 2

        while FileManager.default.fileExists(atPath: copy.path) {
            copy = folder.deletingLastPathComponent().appendingPathComponent("\(original) copy \(number)")
            number += 1
        }

        try FileManager.default.copyItem(at: folder, to: copy)
        return copy
    }

    /// Puts something back from the Trash where it was (Undo of Move to Trash).
    func putBack(from trashed: URL, to place: URL) throws {
        try FileManager.default.moveItem(at: trashed, to: place)
    }

    func copyPath(of url: URL) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url.path, forType: .string)
    }
}
