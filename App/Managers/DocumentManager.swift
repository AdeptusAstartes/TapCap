//
//  DocumentManager.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import Foundation

enum DocumentError: Error, CustomStringConvertible {
    case nothingToRecord(URL)
    case missingProject(URL, URL)
    case cantSave(URL, Error)

    var description: String {
        switch self {
        case .nothingToRecord(let folder):
            return "There's nothing to record in \(folder.lastPathComponent). TapCap looks in it, and in the folders directly inside it, for Maestro flows, Xcode projects with UI tests, and Android projects."

        case .missingProject(let file, let project):
            return "\(file.lastPathComponent) is for \(project.path), which doesn't exist. If the project was moved, change \"workspace\" in the file to where it is now."

        case .cantSave(let url, let error):
            return "Couldn't save \(url.path): \(error.localizedDescription)"
        }
    }
}

/// Finds and saves the TapCap files the app opens, and remembers what was open. The format itself is
/// TapCapCore's `TapCapFile`, and which file is whose its `ProjectFileManager`. Not a singleton: it
/// keeps no state.
struct DocumentManager: Sendable {
    private let projectFileManager = ProjectFileManager()

    /// What something the person opened turns out to be.
    enum Kind: Equatable {

        // An Xcode project or workspace, to pick one of its UI tests.
        case project

        // A folder of flows, Xcode projects or Android projects.
        case folder

        // A single flow or TapCap file.
        case file
    }

    /// What the app had open when it last quit.
    struct LastSession: Equatable {

        /// The folder or project, if it's still there.
        var place: URL?

        /// The TapCap file.
        var file: URL?
    }

    // MARK: - Opening
    func kind(of url: URL) -> Kind {
        if TapCapFile.isXcodeProject(url: url) {
            return .project
        }

        var isFolder: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder)
        return exists && isFolder.boolValue ? .folder : .file
    }

    /// What there is to record in something opened. If that's nothing, the error says what's wrong.
    func contents(of project: URL) throws -> ProjectContents {
        if self.kind(of: project) == .file {
            if MaestroWorkspace.isConfig(url: project) {
                throw TapCapFileError.workspaceConfig(project)
            }

            if !TapCapFile.isFlow(url: project) {
                throw TapCapFileError.notAFlow(project)
            }

            if !MaestroWorkspace.isFlow(file: project) {
                throw TapCapFileError.noAppID(project)
            }
        }

        let contents = ProjectContents.find(in: project)

        if contents.runners.isEmpty {
            throw DocumentError.nothingToRecord(project)
        }

        return contents
    }

    /// A TapCap file someone opened, and its project, if it's a project's file. Where it is now is
    /// remembered, so a file that was moved is found again.
    func openedFile(at url: URL) throws -> (file: TapCapFile, project: URL?) {
        let file = try self.projectFileManager.renamingOldFile(try TapCapFile.load(url: url))

        guard let project = file.workspaceURL else {
            return (file, nil)
        }

        guard FileManager.default.fileExists(atPath: project.path) else {
            throw DocumentError.missingProject(file.url, project)
        }

        self.projectFileManager.remember(file: file)
        return (file, project)
    }

    /// A project's TapCap file, or nil if it isn't set up yet (or its file is gone).
    func projectFile(for project: URL) throws -> TapCapFile? {
        guard let url = self.projectFileManager.file(for: project) else {
            return nil
        }

        return try self.projectFileManager.renamingOldFile(try TapCapFile.load(url: url))
    }

    /// The TapCap file beside a flow, from before projects had one, if it's there.
    func ownFile(flow: URL) throws -> TapCapFile? {
        let url = TapCapFile.url(forFlow: flow)
        return FileManager.default.fileExists(atPath: url.path) ? try TapCapFile.load(url: url) : nil
    }

    // MARK: - Saving
    func save(file: TapCapFile) throws {
        do {
            try file.save()
        } catch {
            throw DocumentError.cantSave(file.url, error)
        }
    }

    /// When the file was last written, to notice edits made outside the app.
    func modificationDate(of file: TapCapFile) -> Date? {
        return (try? FileManager.default.attributesOfItem(atPath: file.url.path))?[.modificationDate] as? Date
    }

    // MARK: - Remembering
    /// What to reopen at launch.
    func lastSession() -> LastSession {
        let state = TapCapState.load()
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

    func remember(file: TapCapFile) {
        TapCapState.remember(file: file.url)
    }

    /// Remembers the folder or project that's open (nil for a single file).
    func remember(place: URL?) {
        TapCapState.remember(workspace: place)
    }

    /// Forgets what was open, so nothing is reopened. Recent places stay.
    func forgetSession() {
        TapCapState.forget()
    }

    /// What was opened recently that still exists, newest first.
    func recentPlaces() -> [URL] {
        return (TapCapState.load().recentPlaces ?? []).map { path in
            return URL(fileURLWithPath: path)
        }.filter { url in
            return FileManager.default.fileExists(atPath: url.path)
        }
    }

    func remember(recent url: URL) {
        TapCapState.remember(recent: url)
    }

    func clearRecentPlaces() {
        TapCapState.clearRecentPlaces()
    }
}
