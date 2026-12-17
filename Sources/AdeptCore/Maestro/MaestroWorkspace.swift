//
//  MaestroWorkspace.swift
//  Adept
//
//  Created on 12/15/26.
//

import Foundation

/// A Maestro workspace: a folder of flows, optionally with a `config.yaml`.
///
/// Its flows are the ones Maestro itself would run for the folder (`isFlowFile` and the
/// `flows:` patterns in Maestro's workspace code): `.yaml` and `.yml` files other than
/// `config.yaml`; by default only those at the top level, or, when `config.yaml` lists `flows:`
/// patterns, the files matching them (which can reach into subfolders). Folder names mean
/// nothing to Maestro, and nothing here.
public struct MaestroWorkspace: Equatable, Sendable {
    public static let configFileName = "config.yaml"

    public var folder: URL

    /// The workspace's flows, sorted by path.
    public var flows: [URL]

    public var name: String {
        return self.folder.lastPathComponent
    }

    public init(folder: URL, flows: [URL]) {
        self.folder = folder
        self.flows = flows
    }

    public static func load(folder: URL) -> MaestroWorkspace {
        let patterns = self.flowPatterns(folder: folder) ?? ["*"]
        let root = folder.standardizedFileURL
        var flows: [URL] = []

        let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey],
                                                        options: [.skipsHiddenFiles, .skipsPackageDescendants])

        while let url = enumerator?.nextObject() as? URL {
            guard AdeptFile.isFlow(url: url), !self.isConfig(url: url) else {
                continue
            }

            let relative = String(url.standardizedFileURL.path.dropFirst(root.path.count + 1))
            let matches = patterns.contains { pattern in
                return self.matches(path: relative, pattern: pattern)
            }

            if matches {
                flows.append(url.standardizedFileURL)
            }
        }

        flows.sort { first, second in
            return first.path.localizedStandardCompare(second.path) == .orderedAscending
        }

        return MaestroWorkspace(folder: root, flows: flows)
    }

    /// A flow's path inside the workspace: "onboarding/sign-in.yaml".
    public func relativePath(of flow: URL) -> String {
        return String(flow.path.dropFirst(self.folder.path.count + 1))
    }

    /// Whether a file is a workspace's `config.yaml` (which Maestro never runs as a flow).
    public static func isConfig(url: URL) -> Bool {
        let name = url.lastPathComponent.lowercased()
        return name == "config.yaml" || name == "config.yml"
    }

    /// The `flows:` list in `config.yaml`, or nil if there isn't one. Only that one key is read,
    /// as a plain list of strings (the form Maestro documents), so Adept needs no YAML parser.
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
