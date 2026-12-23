//
//  ProjectSettingsViewModel.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import Foundation

/// Backs the sheet that sets up a new project or manual recording (what to record, its takes folder and
/// outputs, then a Save panel for its file), and changes them later from File ▸ Project Settings….
@MainActor
@Observable
final class ProjectSettingsViewModel: Identifiable {

    enum Purpose: Equatable {
        case newProject(URL, ProjectContents)
        case newManualRecording

        // The project that's open, to move its settings or takes, or choose another kind of test.
        case change(TapCapFile, ProjectContents)
    }

    let purpose: Purpose

    /// A manual recording's name.
    var name = "" {
        didSet {
            self.followName()
        }
    }

    private(set) var locations: ProjectLocations

    /// The kind of test to record, when there's more than one to choose from.
    var runner = RunnerKind.maestro

    /// The videos each take makes besides its own. Asked here so everyone sees there's a choice.
    var outputs: Set<VideoOutput> = []

    /// Whether each take's video starts once the app is open.
    var startsWhenAppIsOpen = true

    /// Set when the takes folder changed and there are takes in the old one, to ask about them.
    var isAskingToMoveTakes = false

    /// How many takes that question is about.
    private(set) var takeCount = 0

    var errorMessage: String?

    private let finished: (TapCapFile?) -> Void
    private let projectFileManager = ProjectFileManager()
    private let finderManager = FinderManager()

    // A location the person chose stays when the name changes.
    private var hasChosenFile = false
    private var hasChosenFolder = false

    var title: LocalizedStringResource {
        switch self.purpose {
        case .newProject(let project, _):
            return .projectSetUp(name: project.lastPathComponent)

        case .newManualRecording:
            return .projectNewManualRecording

        case .change:
            return .projectSettings
        }
    }

    var saveTitle: LocalizedStringResource {
        return self.isNew ? .projectCreate : .projectSave
    }

    /// Whether this makes a file, rather than changing one. A new file's place is chosen last, in a Save
    /// panel; the sheet shows it only when changing.
    var isNew: Bool {
        if case .change = self.purpose {
            return false
        }

        return true
    }

    var asksForName: Bool {
        return self.purpose == .newManualRecording
    }

    /// The kinds of test in the project; with only one there's nothing to choose.
    var runners: [RunnerKind] {
        switch self.purpose {
        case .newProject(_, let contents), .change(_, let contents):
            return contents.runners

        case .newManualRecording:
            return []
        }
    }

    /// Whether to ask where the video starts. Not for a new project, which has enough to ask, or by hand, where no test
    /// opens the app.
    var asksWhereToStart: Bool {
        return !self.isNew && self.runner != .manual
    }

    var canSave: Bool {
        return !self.asksForName || !self.trimmedName.isEmpty
    }

    private var trimmedName: String {
        return self.name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// - Parameter finished: called once, with the file made or changed, or nil if the person cancelled.
    init(purpose: Purpose, finished: @escaping (TapCapFile?) -> Void) {
        self.purpose = purpose
        self.finished = finished

        switch purpose {
        case .newProject(let project, let contents):
            self.locations = self.projectFileManager.suggestion(for: project)
            self.runner = contents.runners.first ?? .maestro

        case .newManualRecording:
            self.locations = self.projectFileManager.suggestion(name: Self.placeholderName)

        case .change(let file, _):
            self.locations = ProjectLocations(settingsFile: file.url, takesFolder: file.allTakesFolderURL)
            self.runner = file.settings.runner
            self.outputs = Set(file.settings.outputs)
            self.startsWhenAppIsOpen = file.settings.startWhenAppIsOpen
        }
    }

    /// What a manual recording is called until it's given a name.
    static let placeholderName = String(localized: .projectNameDefault)

    // MARK: - Choosing
    func chooseSettingsFile() {
        if let url = self.finderManager.chooseFile(startingAt: self.locations.settingsFile, message: .projectChooseSettingsFile) {
            self.choose(settingsFile: url)
        }
    }

    func chooseTakesFolder() {
        if let url = self.finderManager.chooseFolder(startingAt: self.locations.takesFolder, message: .projectChooseTakesFolder) {
            self.choose(takesFolder: url)
        }
    }

    /// What was chosen in the panel; separate from it, so tests can choose without one. Returns whether it
    /// was taken.
    @discardableResult
    func choose(settingsFile: URL) -> Bool {
        var url = settingsFile

        // The panel lets people type any name, and TapCap knows its files by how they end.
        if !TapCapFile.isTapCapFile(url: url) {
            let name = url.lastPathComponent.replacingOccurrences(of: ".json", with: "").replacingOccurrences(of: ".tapcap", with: "")
            url = url.deletingLastPathComponent().appendingPathComponent(name + TapCapFile.fileExtension)

            // The panel asked about replacing the name typed, not this one.
            if FileManager.default.fileExists(atPath: url.path) {
                self.errorMessage = String(localized: .projectErrorFileExists(name: url.lastPathComponent))
                return false
            }
        }

        self.hasChosenFile = true
        self.locations.settingsFile = url

        // A new project's takes folder is named after its file, unless it was chosen.
        if self.isNew && !self.hasChosenFolder {
            let name = String(url.lastPathComponent.dropLast(TapCapFile.fileExtension.count))
            self.locations.takesFolder = self.locations.takesFolder.deletingLastPathComponent().appendingPathComponent(name)
        }

        return true
    }

    func choose(takesFolder: URL) {
        self.hasChosenFolder = true
        self.locations.takesFolder = takesFolder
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

    /// The sheet's button. A new file is saved where the person chooses in a Save panel, which starts beside
    /// what it records. Cancelling the panel leaves the sheet open.
    func confirm() {
        guard self.isNew else {
            self.save()
            return
        }

        guard self.canSave, let url = self.finderManager.chooseFile(startingAt: self.locations.settingsFile,
                                                                     message: .projectChooseNewFile,
                                                                     prompt: .projectCreateFile) else {
            return
        }

        if self.choose(settingsFile: url) {
            self.save()
        }
    }

    /// Saves the file where it was chosen to go. If that leaves takes behind in the old folder, it asks
    /// about them first.
    func save() {
        guard self.canSave else {
            return
        }

        switch self.purpose {
        case .newProject(let project, _):
            self.finish {
                return try self.projectFileManager.makeFile(project: project, runner: self.runner, outputs: VideoOutput.sorted(outputs: self.outputs),
                                                            locations: self.locations)
            }

        case .newManualRecording:
            self.finish {
                return try self.projectFileManager.makeManualFile(outputs: VideoOutput.sorted(outputs: self.outputs), locations: self.locations)
            }

        case .change(let file, _):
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
        guard case .change(let file, _) = self.purpose else {
            return
        }

        var changed = file.choosing(runner: self.runner)
        changed.settings.outputs = VideoOutput.sorted(outputs: self.outputs)
        changed.settings.startWhenAppIsOpen = self.startsWhenAppIsOpen

        self.finish {
            return try self.projectFileManager.move(file: changed, to: self.locations, movingTakes: movingTakes)
        }
    }

    private func finish(work: () throws -> TapCapFile) {
        do {
            self.finished(try work())
        } catch {
            self.errorMessage = String(localized: .projectErrorSave(reason: error.localizedDescription))
        }
    }
}
