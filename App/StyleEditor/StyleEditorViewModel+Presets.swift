//
//  StyleEditorViewModel+Presets.swift
//  TapCap
//
//  Created on 12/22/26.
//

import TapCapCore
import Foundation

/// The presets people save: `PresetManager` keeps the files, and this decides what happens to the style showing.
extension StyleEditorViewModel {

    /// The person's own preset the style came from, or nil if it came from a built-in one, or the file is gone.
    var customPreset: CustomPreset? {
        return self.shownCustomPresets.first { preset in
            return preset.id == self.style.customPresetID
        }
    }

    /// The person's own presets for the style showing.
    var shownCustomPresets: [CustomPreset] {
        return self.customPresets.filter { preset in
            return preset.style.indicator == self.kind
        }
    }

    /// Whether the person's own preset has changes to save.
    var canUpdatePreset: Bool {
        guard let preset = self.customPreset else {
            return false
        }

        return !preset.matches(style: self.style)
    }

    /// Whether anything a new preset would save has been changed: the settings from the preset, or the color, size, and
    /// effects. Built-in presets don't have those, so they're compared with how the style starts out.
    var canSaveNewPreset: Bool {
        if self.customPreset != nil {
            return self.canUpdatePreset
        }

        let start = TouchStyle.tuned(kind: self.kind)
        let isUntouched = self.style.startingPreset?.matches(style: self.style) == true && self.style.color == start.color
            && self.style.touchSize == start.touchSize && self.effectsOn.isEmpty
        return !isUntouched
    }

    /// A name to start from for a new preset: "Pop 2".
    var suggestedPresetName: String {
        let builtIn = self.style.startingPreset.map { preset in
            return String(localized: .core(name: preset.name))
        }

        return self.presetManager.unusedName(like: self.customPreset?.name ?? builtIn ?? "", alwaysNumbered: true)
    }

    /// Finds presets added or removed outside TapCap.
    func refreshPresets() {
        let presets = self.presetManager.presets()

        if presets != self.customPresets {
            self.customPresets = presets
        }
    }

    // MARK: - Names
    /// Why a preset can't have a name, or nil if it can.
    ///
    /// - Parameter renamed: the preset getting the name, which can keep its own. Nil for a new one.
    func problem(presetName: String, renamed: CustomPreset?) -> String? {
        let name = Self.trimmed(name: presetName)
        let isOwnName = renamed?.name.localizedCaseInsensitiveCompare(name) == .orderedSame

        if !isOwnName && self.presetManager.isTaken(name: name) {
            return String(localized: .stylePresetNameTaken(name: name))
        }

        return nil
    }

    func isUsable(presetName: String, renamed: CustomPreset?) -> Bool {
        return !Self.trimmed(name: presetName).isEmpty && self.problem(presetName: presetName, renamed: renamed) == nil
    }

    private static func trimmed(name: String) -> String {
        return name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Saving
    /// Saves the style as a new preset, and picks it.
    func saveNewPreset(name: String) {
        self.changeFiles {
            let preset = try self.presetManager.add(style: self.style, name: Self.trimmed(name: name))
            self.style.customPresetID = preset.id
        }
    }

    /// Saves the style's changes to the person's own preset it came from.
    func updatePreset() {
        guard let preset = self.customPreset else {
            return
        }

        self.changeFiles {
            try _ = self.presetManager.update(preset: preset, style: self.style)
        }
    }

    func rename(preset: CustomPreset, to name: String) {
        self.changeFiles {
            try _ = self.presetManager.rename(preset: preset, to: Self.trimmed(name: name))
        }
    }

    /// Moves a preset to the Trash. The style keeps its look, as a changed version of the built-in preset.
    func delete(preset: CustomPreset) {
        self.changeFiles {
            try self.presetManager.delete(preset: preset)

            if self.style.customPresetID == preset.id {
                self.style.customPresetID = ""
            }
        }
    }

    // MARK: - Sharing
    /// Asks for a folder, and puts a copy of every preset in it, whichever style it's for.
    func exportPresets() {
        guard let folder = self.finderManager.chooseFolder(startingAt: .desktopDirectory.appendingPathComponent("Presets"),
                                                           message: .stylePresetExportMessage) else {
            return
        }

        self.changeFiles {
            try self.presetManager.exportPresets(to: folder)
        }
    }

    /// Asks for preset files to add.
    func importPresets() {
        let urls = self.finderManager.chooseFiles(fileExtension: PresetManager.fileExtension, message: .stylePresetImportMessage,
                                                  prompt: .stylePresetImportButton)
        self.importPresets(from: urls)
    }

    /// Adds presets from files, and picks the first, unless a take is being recorded.
    func importPresets(from urls: [URL]) {
        var first: CustomPreset?

        for url in urls {
            self.changeFiles {
                let preset = try self.presetManager.importPreset(from: url)
                first = first ?? preset
            }
        }

        if let first, !self.isLocked() {
            self.style = first.style
        }
    }

    /// Shows the preset's file in the Finder.
    func showInFinder(preset: CustomPreset) {
        self.finderManager.show(url: preset.url)
    }

    /// Does something to the files, then lists them again. If it fails, an alert says why.
    private func changeFiles(change: () throws -> Void) {
        do {
            try change()
        } catch let error as TapCapFileError {
            self.errorMessage = error.description
        } catch {
            self.errorMessage = error.localizedDescription
        }

        self.refreshPresets()
    }
}
