//
//  ProjectFileManager.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

/// Where a project's settings and takes are kept.
public struct ProjectLocations: Equatable, Sendable {

    /// The TapCap file.
    public var settingsFile: URL
    public var takesFolder: URL

    public init(settingsFile: URL, takesFolder: URL) {
        self.settingsFile = settingsFile
        self.takesFolder = takesFolder
    }
}

/// Knows which TapCap file belongs to which project, and makes and moves them. People choose where the
/// file goes, so it can't be found by looking beside the project: `TapCapState` remembers it. It keeps
/// no state of its own, so it isn't a singleton.
public struct ProjectFileManager: Sendable {
    private let stateURL: URL
    private let home: URL

    public init(stateURL: URL = TapCapState.url, home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.stateURL = stateURL
        self.home = home
    }

    // MARK: - Finding
    /// The TapCap file of a project (the folder, Xcode project, or flow opened), if it has one and it's
    /// still where it was.
    public func file(for project: URL) -> URL? {
        return TapCapState.load(from: self.stateURL).tapCapFiles?[Self.key(project: project)].map { path in
            return URL(fileURLWithPath: path)
        }.flatMap { url in
            return FileManager.default.fileExists(atPath: url.path) ? url : nil
        }
    }

    /// The TapCap file of the project something is in: a flow in an opened folder, say. If projects are
    /// inside each other, the innermost.
    public func file(containing target: URL) -> URL? {
        var place = target.standardizedFileURL

        while place.path != "/" {
            if let file = self.file(for: place) {
                return file
            }

            place = place.deletingLastPathComponent().standardizedFileURL
        }

        return nil
    }

    /// Remembers where a project's file is.
    public func remember(file: TapCapFile) {
        guard let project = file.workspaceURL else {
            return
        }

        var state = TapCapState.load(from: self.stateURL)
        var files = state.tapCapFiles ?? [:]
        files[Self.key(project: project)] = file.url.path
        state.tapCapFiles = files
        state.save(to: self.stateURL)
    }

    /// A project file with the old ending (`.tapcap.json`) renamed to the new one, and remembered there. The
    /// same file if it already has the new ending, or a file with the new name is in the way.
    public func renamingOldFile(_ file: TapCapFile) throws -> TapCapFile {
        guard file.url.lastPathComponent.hasSuffix(TapCapFile.oldFileExtension) else {
            return file
        }

        let renamed = file.url.deletingLastPathComponent().appendingPathComponent(file.name + TapCapFile.fileExtension)

        if FileManager.default.fileExists(atPath: renamed.path) {
            return file
        }

        try FileManager.default.moveItem(at: file.url, to: renamed)
        var moved = file
        moved.url = renamed
        self.remember(file: moved)
        return moved
    }

    // MARK: - Making
    /// Where to put a new project's file and takes, unless the person says otherwise. The file goes with what
    /// it records: in the folder that was opened, or beside the Xcode project or flow, where it can be kept
    /// with them (people often move it up, to the top of their repository). The takes go in the folder used
    /// last for takes, under the project's name.
    public func suggestion(for project: URL) -> ProjectLocations {
        var isFolder: ObjCBool = false
        let isPlainFolder = FileManager.default.fileExists(atPath: project.path, isDirectory: &isFolder) && isFolder.boolValue
            && !TapCapFile.isXcodeProject(url: project)
        let folder = isPlainFolder ? project : project.deletingLastPathComponent()
        return self.suggestion(name: Self.name(project: project), in: folder)
    }

    /// The same for something with no project, by name: the file goes in the folder used last for them, or
    /// ~/Documents/TapCap. A name that's already used gets a number.
    public func suggestion(name: String) -> ProjectLocations {
        let state = TapCapState.load(from: self.stateURL)
        let files = state.tapCapFilesFolder.map(URL.init(fileURLWithPath:)) ?? self.home.appendingPathComponent("Documents/TapCap")
        return self.suggestion(name: name, in: files)
    }

    private func suggestion(name: String, in files: URL) -> ProjectLocations {
        let state = TapCapState.load(from: self.stateURL)
        let takes = state.takesFolder.map(URL.init(fileURLWithPath:)) ?? self.home.appendingPathComponent("Movies/TapCap")
        let safeName = name.replacingOccurrences(of: "/", with: "-")
        var number = 1

        while true {
            let numbered = number == 1 ? safeName : "\(safeName) \(number)"
            let locations = ProjectLocations(settingsFile: files.appendingPathComponent(numbered + TapCapFile.fileExtension),
                                             takesFolder: takes.appendingPathComponent(numbered))
            let isTaken = [locations.settingsFile, locations.takesFolder].contains { url in
                return FileManager.default.fileExists(atPath: url.path)
            }

            if !isTaken {
                return locations
            }

            number += 1
        }
    }

    /// Makes a project's TapCap file, with the default settings, and remembers it.
    ///
    /// - Parameter runner: the kind of test chosen for it.
    public func makeFile(project: URL, runner: RunnerKind, outputs: [VideoOutput] = [], locations: ProjectLocations) throws -> TapCapFile {
        var file = TapCapFile.makeProject(workspace: project, runner: runner, url: locations.settingsFile, takesFolder: locations.takesFolder)
        file.settings.outputs = outputs
        try self.saveNew(file: file, locations: locations, isManual: false)
        self.remember(file: file)
        return file
    }

    /// Makes a TapCap file for touches made by hand.
    public func makeManualFile(outputs: [VideoOutput] = [], locations: ProjectLocations) throws -> TapCapFile {
        var file = TapCapFile.makeManual(url: locations.settingsFile, takesFolder: locations.takesFolder)
        file.settings.outputs = outputs
        try self.saveNew(file: file, locations: locations, isManual: true)
        return file
    }

    /// Saves a new file, and remembers the folders chosen, to offer them next time. A project's file goes
    /// with its project, so only a manual recording's folder is offered again.
    private func saveNew(file: TapCapFile, locations: ProjectLocations, isManual: Bool) throws {
        try FileManager.default.createDirectory(at: file.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try file.save()
        var state = TapCapState.load(from: self.stateURL)

        if isManual {
            state.tapCapFilesFolder = locations.settingsFile.deletingLastPathComponent().path
        }

        state.takesFolder = locations.takesFolder.deletingLastPathComponent().path
        state.save(to: self.stateURL)
    }

    // MARK: - Moving
    /// How many takes a file has, in all of its tests' folders.
    public func takeCount(file: TapCapFile) -> Int {
        return Self.folders(in: file.allTakesFolderURL).reduce(0) { count, folder in
            if Take.looksLikeTake(folder: folder) {
                return count + 1
            }

            return count + Self.folders(in: folder).count { inner in
                return Take.looksLikeTake(folder: inner)
            }
        }
    }

    /// Moves a project's settings and takes. The takes go first: if that fails, the file still says
    /// where they were, so trying again moves the rest.
    ///
    /// - Parameter movingTakes: false leaves the existing takes where they are.
    public func move(file: TapCapFile, to locations: ProjectLocations, movingTakes: Bool) throws -> TapCapFile {
        if movingTakes {
            try self.moveTakes(from: file.allTakesFolderURL, to: locations.takesFolder)
        }

        let moved = file.moved(to: locations.settingsFile, takesFolder: locations.takesFolder)
        try FileManager.default.createDirectory(at: moved.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try moved.save()

        if moved.url.standardizedFileURL != file.url.standardizedFileURL {
            try FileManager.default.removeItem(at: file.url)
        }

        self.remember(file: moved)
        return moved
    }

    /// Moves the takes, and the tests' folders of takes. Anything else in the folder stays.
    private func moveTakes(from old: URL, to new: URL) throws {
        let new = new.standardizedFileURL

        guard old.path != new.path else {
            return
        }

        try FileManager.default.createDirectory(at: new, withIntermediateDirectories: true)

        for folder in Self.folders(in: old) {
            let holdsTakes = Take.looksLikeTake(folder: folder) || Self.folders(in: folder).contains { inner in
                return Take.looksLikeTake(folder: inner)
            }

            if holdsTakes && folder.path != new.path {
                try FileManager.default.moveItem(at: folder, to: new.appendingPathComponent(folder.lastPathComponent))
            }
        }
    }

    // MARK: - Helpers
    private static func folders(in folder: URL) -> [URL] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []

        return names.sorted().map { name in
            return folder.appendingPathComponent(name)
        }.filter { url in
            var isFolder: ObjCBool = false
            return FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder) && isFolder.boolValue
        }
    }

    private static func key(project: URL) -> String {
        return project.standardizedFileURL.path
    }

    /// What to call a project. Folders of flows and tests tend to be named "maestro" or "android", so
    /// one inside a repository gets the repository's name too: "HikingApp-maestro".
    static func name(project: URL) -> String {
        let name = project.deletingPathExtension().lastPathComponent

        guard !TapCapFile.isXcodeProject(url: project), let repository = GitRepository.root(containing: project),
              repository != project.standardizedFileURL else {
            return name
        }

        return "\(repository.lastPathComponent)-\(name)"
    }
}
