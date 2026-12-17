//
//  DocumentManager.swift
//  Adept
//
//  Created on 12/17/26.
//

import AdeptCore
import Foundation

enum DocumentError: Error, CustomStringConvertible {
    case cantCreate(URL, Error)
    case cantSave(URL, Error)

    var description: String {
        switch self {
        case .cantCreate(let url, let error):
            return "Couldn't create \(url.path): \(error.localizedDescription)"

        case .cantSave(let url, let error):
            return "Couldn't save \(url.path): \(error.localizedDescription)"
        }
    }
}

/// Finds, makes and saves the Adept files the app opens, and remembers what was open. The format
/// itself is AdeptCore's `AdeptFile`. Not a singleton: it keeps no state.
struct DocumentManager: Sendable {

    /// What something the person opened turns out to be.
    enum Kind: Equatable {

        // An Xcode project or workspace, to pick one of its UI tests.
        case project

        // A folder of flows, Xcode projects or Android projects.
        case folder

        // A single flow or Adept file.
        case file
    }

    /// What the app had open when it last quit.
    struct LastSession: Equatable {

        /// The folder or project, if it's still there.
        var place: URL?

        /// The Adept file.
        var file: URL?
    }

    // MARK: - Opening
    func kind(of url: URL) -> Kind {
        if AdeptFile.isXcodeProject(url: url) {
            return .project
        }

        var isFolder: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder)
        return exists && isFolder.boolValue ? .folder : .file
    }

    /// An Adept file, or a flow's Adept file (made with the default settings if it's missing).
    func file(at url: URL) throws -> AdeptFile {
        if MaestroWorkspace.isConfig(url: url) {
            throw AdeptFileError.workspaceConfig(url)
        }

        if AdeptFile.isAdeptFile(url: url) {
            return try self.checked(file: AdeptFile.load(url: url))
        }

        guard AdeptFile.isFlow(url: url) else {
            throw AdeptFileError.notAFlow(url)
        }

        return try self.checked(file: self.existing(or: AdeptFile.makeNew(flow: url)))
    }

    /// A UI test's Adept file: the one beside the project named after the test, made with the
    /// default settings if it's missing.
    func file(test: String, project: URL, scheme: String) throws -> AdeptFile {
        return try self.checked(file: self.existing(or: AdeptFile.makeNew(project: project, scheme: scheme, test: test)))
    }

    /// An Android test's Adept file: the one in the project's folder named after the test, made with the
    /// default settings if it's missing.
    func file(androidTest test: String, module: String, variant: String, project: URL) throws -> AdeptFile {
        return try self.checked(file: self.existing(or: AdeptFile.makeNew(gradleProject: project, module: module, variant: variant, test: test)))
    }

    /// The Adept file of a recording made by hand, `~/Movies/Adept/<name>/<name>.adept.json` with
    /// its takes beside it. One that already exists under that name is used as it is.
    func manualRecording(name: String) throws -> URL {
        let safeName = name.replacingOccurrences(of: "/", with: "-")
        let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Movies/Adept").appendingPathComponent(safeName)
        let file = AdeptFile.makeManual(name: safeName, folder: folder)

        do {
            if !FileManager.default.fileExists(atPath: file.url.path) {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try file.save()
            }
        } catch {
            throw DocumentError.cantCreate(file.url, error)
        }

        return file.url
    }

    /// The Adept file already at a new one's place, or the new one, saved.
    private func existing(or new: AdeptFile) throws -> AdeptFile {
        if let existing = try new.existing() {
            return existing
        }

        try new.save()
        return new
    }

    /// The file, once what it runs is known to exist.
    private func checked(file: AdeptFile) throws -> AdeptFile {
        try file.runner.checkTarget()
        return file
    }

    // MARK: - Saving
    func save(file: AdeptFile) throws {
        do {
            try file.save()
        } catch {
            throw DocumentError.cantSave(file.url, error)
        }
    }

    /// When the file was last written, to notice edits made outside the app.
    func modificationDate(of file: AdeptFile) -> Date? {
        return (try? FileManager.default.attributesOfItem(atPath: file.url.path))?[.modificationDate] as? Date
    }

    // MARK: - Remembering
    /// What to reopen at launch.
    func lastSession() -> LastSession {
        let state = AdeptState.load()
        let place = state.lastWorkspace.map { path in
            return URL(fileURLWithPath: path)
        }.flatMap { url in
            return FileManager.default.fileExists(atPath: url.path) ? url : nil
        }
        let file = state.lastFile.map { path in
            return URL(fileURLWithPath: path)
        }
        return LastSession(place: place, file: file)
    }

    func remember(file: AdeptFile) {
        AdeptState.remember(file: file.url)
    }

    /// Remembers the folder or project that's open (nil for a single file).
    func remember(place: URL?) {
        AdeptState.remember(workspace: place)
    }

    /// Forgets what was open, so nothing is reopened. Recent places stay.
    func forgetSession() {
        AdeptState.forget()
    }

    /// What was opened recently that still exists, newest first.
    func recentPlaces() -> [URL] {
        return (AdeptState.load().recentPlaces ?? []).map { path in
            return URL(fileURLWithPath: path)
        }.filter { url in
            return FileManager.default.fileExists(atPath: url.path)
        }
    }

    func remember(recent url: URL) {
        AdeptState.remember(recent: url)
    }

    func clearRecentPlaces() {
        AdeptState.clearRecentPlaces()
    }
}
