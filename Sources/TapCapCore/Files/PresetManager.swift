//
//  PresetManager.swift
//  TapCap
//
//  Created on 12/22/26.
//

import Foundation

/// Reads and saves the presets people make. Each is a file of its own in Application Support, not in a project,
/// so it can be used in all of them. A project never needs the file: it keeps a full copy of its style. Not a
/// singleton: it keeps no state.
public struct PresetManager: Sendable {
    public static let fileExtension = "tapcappreset"

    /// Where the presets are.
    public let folder: URL

    /// What a preset's file has in it. It's part of a TapCap file, so it's read and upgraded as one.
    private struct Contents: Encodable {
        let tapcap: Int
        let style: TouchStyle
    }

    public static var defaultFolder: URL {
        return TapCapState.url.deletingLastPathComponent().appendingPathComponent("Presets")
    }

    public init(folder: URL = Self.defaultFolder) {
        self.folder = folder
    }

    public static func isPreset(url: URL) -> Bool {
        return url.pathExtension.lowercased() == Self.fileExtension
    }

    // MARK: - Reading
    /// Every preset, by name. A file that can't be read, or has no ID, is left out. So is a copy made in the Finder,
    /// which has the same ID as the original.
    public func presets() -> [CustomPreset] {
        let files = (try? FileManager.default.contentsOfDirectory(at: self.folder, includingPropertiesForKeys: nil)) ?? []
        var ids: Set<String> = []

        return files.filter { file in
            return Self.isPreset(url: file)
        }.compactMap { file in
            // From our own folder's path, as the system can spell it differently (/private/var for /var).
            return try? self.load(url: self.folder.appendingPathComponent(file.lastPathComponent))
        }.sorted { first, second in
            return first.name.localizedStandardCompare(second.name) == .orderedAscending
        }.filter { preset in
            return !preset.id.isEmpty && ids.insert(preset.id).inserted
        }
    }

    private static func makeID() -> String {
        return UUID().uuidString
    }

    private func load(url: URL) throws -> CustomPreset {
        let data = try Data(contentsOf: url)
        let style = try TapCapFileParser.parse(data: data, url: url, defaults: TapCapSettings()).settings.style
        return CustomPreset(url: url, style: style)
    }

    // MARK: - Names
    /// Whether a preset has this name already. Capitals don't matter, as they don't in file names.
    public func isTaken(name: String) -> Bool {
        return FileManager.default.fileExists(atPath: self.url(name: name).path)
    }

    /// A name nothing has yet: the one given, or with a number after it ("Pop 2").
    ///
    /// - Parameter alwaysNumbered: don't use the name by itself, even if it's free.
    public func unusedName(like name: String, alwaysNumbered: Bool = false) -> String {
        if !alwaysNumbered && !self.isTaken(name: name) {
            return name
        }

        // "Pop 2" is followed by "Pop 3", not "Pop 2 2".
        let base = name.replacing(/\s\d+$/, with: "")
        var number = 2

        while self.isTaken(name: "\(base) \(number)") {
            number += 1
        }

        return "\(base) \(number)"
    }

    /// A slash can't be in a file's name.
    private func url(name: String) -> URL {
        let safeName = name.replacingOccurrences(of: "/", with: "-")
        return self.folder.appendingPathComponent(safeName).appendingPathExtension(Self.fileExtension)
    }

    // MARK: - Saving
    /// Saves a style as a new preset. It never replaces one: a name that's taken gets a number.
    public func add(style: TouchStyle, name: String) throws -> CustomPreset {
        return try self.add(style: style, name: name, id: Self.makeID())
    }

    private func add(style: TouchStyle, name: String, id: String) throws -> CustomPreset {
        try FileManager.default.createDirectory(at: self.folder, withIntermediateDirectories: true)
        return try self.save(style: style, id: id, to: self.url(name: self.unusedName(like: name)))
    }

    /// Replaces a preset's values with a style's.
    public func update(preset: CustomPreset, style: TouchStyle) throws -> CustomPreset {
        return try self.save(style: style, id: preset.id, to: preset.url)
    }

    public func rename(preset: CustomPreset, to name: String) throws -> CustomPreset {
        let url = self.url(name: name)
        try FileManager.default.moveItem(at: preset.url, to: url)
        return try self.load(url: url)
    }

    /// Moves a preset to the Trash.
    public func delete(preset: CustomPreset) throws {
        try FileManager.default.trashItem(at: preset.url, resultingItemURL: nil)
    }

    private func save(style: TouchStyle, id: String, to url: URL) throws -> CustomPreset {
        var style = style
        style.customPresetID = id
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        var data = try encoder.encode(Contents(tapcap: TapCapFile.formatVersion, style: style))
        data.append(10)
        try data.write(to: url, options: .atomic)
        return CustomPreset(url: url, style: style)
    }

    // MARK: - Sharing
    /// Puts a copy of every preset in another folder, replacing nothing there. The copies keep their IDs, so
    /// projects moved to another Mac with them still know them.
    public func exportPresets(to folder: URL) throws {
        let destination = PresetManager(folder: folder)
        let existing = destination.presets()

        for preset in self.presets() {
            let isThere = existing.contains { other in
                return other.style == preset.style
            }

            if !isThere {
                try _ = destination.add(style: preset.style, name: preset.name, id: preset.id)
            }
        }
    }

    /// Adds a preset from a file, which stays where it is. One that's here already isn't added twice, and one
    /// that's been changed since is added beside the one that's here, with an ID of its own.
    public func importPreset(from url: URL) throws -> CustomPreset {
        let imported = try self.load(url: url)
        let existing = self.presets().first { preset in
            return preset.id == imported.id
        }

        if let existing, existing.style == imported.style {
            return existing
        }

        let isNew = existing == nil && !imported.id.isEmpty
        return try self.add(style: imported.style, name: imported.name, id: isNew ? imported.id : Self.makeID())
    }
}
