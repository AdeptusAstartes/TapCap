//
//  MaestroWorkspace.swift
//  TapCap
//
//  Created on 12/15/26.
//

import Foundation

/// A Maestro workspace: a folder of flows, optionally with a `config.yaml`.
///
/// Its own flows are the ones Maestro itself would run for the folder: by default those at the top
/// level, or, when `config.yaml` lists `flows:` patterns, the files matching them (which can reach into
/// subfolders). What's in subfolders otherwise may be helpers for other flows or tests of their own;
/// nothing in the files says which, so they're all listed, by folder.
public struct MaestroWorkspace: Equatable, Sendable {

    /// A folder inside the workspace with flows Maestro wouldn't run by itself.
    public struct Subfolder: Equatable, Sendable {

        /// Its path in the workspace: "subflows".
        public var name: String
        public var flows: [URL]
    }

    public static let configFileName = "config.yaml"

    public var folder: URL

    /// The flows Maestro would run, sorted by path.
    public var flows: [URL]

    /// The other flows, by folder.
    public var subfolders: [Subfolder]

    public var name: String {
        return self.folder.lastPathComponent
    }

    public var allFlows: [URL] {
        return self.flows + self.subfolders.flatMap(\.flows)
    }

    /// The workspaces in an opened folder: the folder itself, or if it has no flows of its own, the
    /// folders directly inside it that do ("maestro", ".maestro"), sorted by name.
    public static func find(in folder: URL) -> [MaestroWorkspace] {
        let own = self.load(folder: folder)

        if !own.flows.isEmpty {
            return [own]
        }

        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []

        return names.sorted { first, second in
            return first.localizedStandardCompare(second) == .orderedAscending
        }.filter { name in
            return !SkippedFolders.names.contains(name)
        }.map { name in
            return self.load(folder: folder.appendingPathComponent(name))
        }.filter { workspace in
            return !workspace.flows.isEmpty
        }
    }

    /// Reads one folder as a workspace. One without any flows of its own is empty, whatever is in its
    /// subfolders.
    public static func load(folder: URL) -> MaestroWorkspace {
        let root = folder.standardizedFileURL
        let patterns = self.flowPatterns(folder: root)
        let files = self.flowFiles(in: root, deep: patterns != nil)

        let flows = files.filter { file in
            return (patterns ?? ["*"]).contains { pattern in
                return self.matches(path: self.relativePath(of: file, in: root), pattern: pattern)
            }
        }

        if flows.isEmpty {
            return MaestroWorkspace(folder: root, flows: [], subfolders: [])
        }

        let others = self.flowFiles(in: root, deep: true).filter { file in
            return !flows.contains(file) && file.deletingLastPathComponent().path != root.path
        }
        let byFolder = Dictionary(grouping: others) { file in
            return self.relativePath(of: file.deletingLastPathComponent(), in: root)
        }
        let subfolders = byFolder.map { name, flows in
            return Subfolder(name: name, flows: flows)
        }.sorted { first, second in
            return first.name.localizedStandardCompare(second.name) == .orderedAscending
        }

        return MaestroWorkspace(folder: root, flows: flows, subfolders: subfolders)
    }

    /// Whether a YAML file is a flow: its configuration, above the first `---`, has an `appId` or a
    /// `url`. Maestro refuses a flow without one, and other YAML files (docker-compose.yml) don't have
    /// them there. Nothing else is checked: a flow with a mistake in it is still a flow, and running it
    /// says what's wrong.
    public static func isFlow(file: URL) -> Bool {
        guard TapCapFile.isFlow(url: file), !self.isConfig(url: file), let text = try? String(contentsOf: file, encoding: .utf8) else {
            return false
        }

        var hasStarted = false

        for line in text.split(whereSeparator: \.isNewline) {
            if line.hasPrefix("---") {

                // A file may open with one, before its configuration.
                if hasStarted {
                    return false
                }

                hasStarted = true
                continue
            }

            if line.firstMatch(of: /^["']?(appId|url)["']?\s*:/) != nil {
                return true
            }

            if !line.hasPrefix("#") && !line.allSatisfy(\.isWhitespace) {
                hasStarted = true
            }
        }

        return false
    }

    /// The flows in a folder, sorted by path; with `deep`, in the folders inside it too.
    private static func flowFiles(in root: URL, deep: Bool) -> [URL] {
        var files: [URL] = []
        let options: FileManager.DirectoryEnumerationOptions = deep ? [.skipsHiddenFiles, .skipsPackageDescendants] : [.skipsHiddenFiles, .skipsSubdirectoryDescendants]
        let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil, options: options)

        while let url = enumerator?.nextObject() as? URL {
            if SkippedFolders.names.contains(url.lastPathComponent) {
                enumerator?.skipDescendants()
            } else if self.isFlow(file: url) {
                files.append(url.standardizedFileURL)
            }
        }

        return files.sorted { first, second in
            return first.path.localizedStandardCompare(second.path) == .orderedAscending
        }
    }

    private static func relativePath(of url: URL, in root: URL) -> String {
        return String(url.path.dropFirst(root.path.count + 1))
    }

    /// A flow's path inside the workspace: "onboarding/sign-in.yaml".
    public func relativePath(of flow: URL) -> String {
        return Self.relativePath(of: flow, in: self.folder)
    }

    /// Whether a file is a workspace's `config.yaml` (which Maestro never runs as a flow).
    public static func isConfig(url: URL) -> Bool {
        let name = url.lastPathComponent.lowercased()
        return name == "config.yaml" || name == "config.yml"
    }

    /// The `flows:` list in `config.yaml`, or nil if there isn't one. Only that one key is read,
    /// as a plain list of strings (the form Maestro documents), so TapCap needs no YAML parser.
    static func flowPatterns(folder: URL) -> [String]? {
        guard let text = try? String(contentsOf: folder.appendingPathComponent(self.configFileName), encoding: .utf8) else {
            return nil
        }

        var patterns: [String] = []
        var inFlows = false

        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = rawLine.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? ""
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.isEmpty {
                continue
            }

            let indented = line.first == " " || line.first == "\t"

            if !indented {
                inFlows = trimmed.hasPrefix("flows:")

                // The inline form: flows: ["*", "onboarding/*"]
                if inFlows, let open = trimmed.firstIndex(of: "["), let close = trimmed.lastIndex(of: "]") {
                    for item in trimmed[trimmed.index(after: open)..<close].split(separator: ",") {
                        patterns.append(self.unquote(text: String(item)))
                    }
                }

                continue
            }

            if inFlows && trimmed.hasPrefix("-") {
                patterns.append(self.unquote(text: String(trimmed.dropFirst())))
            }
        }

        let cleaned = patterns.filter { pattern in
            return !pattern.isEmpty
        }

        return cleaned.isEmpty ? nil : cleaned
    }

    /// Glob matching like Maestro's: `*` stays within a folder, `**` crosses folders.
    static func matches(path: String, pattern: String) -> Bool {
        if pattern.contains("**") {
            let flattened = pattern.replacingOccurrences(of: "**/", with: "*").replacingOccurrences(of: "**", with: "*")
            return fnmatch(flattened, path, 0) == 0
        }

        return fnmatch(pattern, path, FNM_PATHNAME) == 0
    }

    private static func unquote(text: String) -> String {
        return text.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
    }
}
