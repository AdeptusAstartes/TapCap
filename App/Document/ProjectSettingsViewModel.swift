//
//  ProjectSettingsViewModel.swift
//  Adept
//
//  Created on 12/17/26.
//

import AdeptCore
import Foundation

/// Backs the sheet that says where a project's settings file and takes go: shown once, when a project is
/// first opened or a manual recording is made, and again from File ▸ Project Settings….
@MainActor
@Observable
final class ProjectSettingsViewModel: Identifiable {

    enum Purpose: Equatable {
        case newProject(URL)
        case newManualRecording

        // The project that's open, to move its settings or takes.
        case change(AdeptFile)
    }

    let purpose: Purpose

    /// A manual recording's name.
    var name = "" {
        didSet {
            self.followName()
        }
    }

    private(set) var locations: ProjectLocations

    /// Set when the takes folder changed and there are takes in the old one, to ask about them.
    var isAskingToMoveTakes = false

    /// How many takes that question is about.
    private(set) var takeCount = 0

    var errorMessage: String?

    private let finished: (AdeptFile?) -> Void
    private let projectFileManager = ProjectFileManager()
    private let finderManager = FinderManager()

    // A location the person chose stays when the name changes.
    private var hasChosenFile = false
    private var hasChosenFolder = false

    var title: String {
        switch self.purpose {
        case .newProject(let project):
            return "Set Up \(project.lastPathComponent)"

        case .newManualRecording:
            return "New Manual Recording"

        case .change:
            return "Project Settings"
        }
    }

    var saveTitle: String {
        if case .change = self.purpose {
            return "Save"
        }

        return "Create"
    }

    var asksForName: Bool {
        return self.purpose == .newManualRecording
    }

    var canSave: Bool {
        return !self.asksForName || !self.trimmedName.isEmpty
    }

    private var trimmedName: String {
        return self.name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// - Parameter finished: called once, with the file made or changed, or nil if the person cancelled.
    init(purpose: Purpose, finished: @escaping (AdeptFile?) -> Void) {
        self.purpose = purpose
        self.finished = finished

        switch purpose {
        case .newProject(let project):
            self.locations = self.projectFileManager.suggestion(for: project)

        case .newManualRecording:
            self.locations = self.projectFileManager.suggestion(name: Self.placeholderName)

        case .change(let file):
            self.locations = ProjectLocations(settingsFile: file.url, takesFolder: file.allTakesFolderURL)
        }
    }

    /// What a manual recording is called until it's given a name.
    static let placeholderName = "Manual Recording"

    // MARK: - Choosing
    func chooseSettingsFile() {
        guard var url = self.finderManager.chooseFile(startingAt: self.locations.settingsFile, message: "Choose where to save the settings file.") else {
            return
        }

        // The panel lets people type any name, and Adept knows its files by how they end.
        if !AdeptFile.isAdeptFile(url: url) {
            let name = url.lastPathComponent.replacingOccurrences(of: ".json", with: "").replacingOccurrences(of: ".adept", with: "")
            url = url.deletingLastPathComponent().appendingPathComponent(name + AdeptFile.fileExtension)

            // The panel asked about replacing the name typed, not this one.
            if FileManager.default.fileExists(atPath: url.path) {
                self.errorMessage = "There's already a file named \(url.lastPathComponent) there. Choose another name."
                return
            }
        }

        self.hasChosenFile = true
        self.locations.settingsFile = url
    }

    func chooseTakesFolder() {
        if let url = self.finderManager.chooseFolder(startingAt: self.locations.takesFolder, message: "Choose the folder for the takes.") {
            self.hasChosenFolder = true
            self.locations.takesFolder = url
        }
    }

    private func followName() {
        let suggestion = self.projectFileManager.suggestion(name: self.trimmedName.isEmpty ? Self.placeholderName : self.trimmedName)

        if !self.hasChosenFile {
            self.locations.settingsFile = suggestion.settingsFile
        }

        if !self.hasChosenFolder {
            self.locations.takesFolder = suggestion.takesFolder
        }
    }

    // MARK: - Finishing
    func cancel() {
        self.finished(nil)
    }

    /// Saves the file where it was chosen to go. If that leaves takes behind in the old folder, it asks
    /// about them first.
    func save() {
        guard self.canSave else {
            return
        }

        switch self.purpose {
        case .newProject(let project):
            self.finish {
                return try self.projectFileManager.makeFile(project: project, locations: self.locations)
            }

        case .newManualRecording:
            self.finish {
                return try self.projectFileManager.makeManualFile(locations: self.locations)
            }

        case .change(let file):
            let isNewFolder = file.allTakesFolderURL.path != self.locations.takesFolder.standardizedFileURL.path
            self.takeCount = isNewFolder ? self.projectFileManager.takeCount(file: file) : 0

            if self.takeCount > 0 {
                self.isAskingToMoveTakes = true
            } else {
                self.change(movingTakes: false)
            }
        }
    }

    /// Makes the change, with the answer to whether the takes move too.
    func change(movingTakes: Bool) {
        guard case .change(let file) = self.purpose else {
            return
        }

        self.finish {
            return try self.projectFileManager.move(file: file, to: self.locations, movingTakes: movingTakes)
        }
    }

    private func finish(work: () throws -> AdeptFile) {
        do {
            self.finished(try work())
        } catch {
            self.errorMessage = "Couldn't save it: \(error.localizedDescription)"
        }
    }
}
