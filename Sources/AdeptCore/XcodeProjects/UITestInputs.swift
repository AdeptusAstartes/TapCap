//
//  UITestInputs.swift
//  Adept
//
//  Created on 12/17/26.
//

import CryptoKit
import Foundation
import PathKit
import XcodeProj

/// The files that decide which tests a scheme has: the scheme (or its test plans), the project
/// file, and the sources of the scheme's test targets. Listing tests needs a build; when none of
/// these has changed, the last list still holds, so nothing needs building.
///
/// Projects are read with XcodeProj (Tuist's library), which follows Xcode's project formats. When
/// a project can't be read that way, every file in the project's folder counts: always right, just
/// sometimes rebuilding for a change that didn't touch the tests.
///
/// App code isn't an input, so editing the app never rebuilds the tests. See README.md.
public struct UITestInputs: Equatable, Sendable {

    /// Single files: the scheme, test plans, project files.
    public var files: [URL]

    /// Folders whose files all count: folder-based targets, or the project's folder as a fallback.
    public var folders: [URL]

    /// Whether the scheme's test targets were found (false: the project's whole folder counts).
    public var isPrecise: Bool

    /// Everything to watch for changes.
    public var watchedPaths: [URL] {
        return self.files + self.folders
    }

    /// Finds the inputs of a scheme in an Xcode project or workspace.
    public static func find(project: URL, scheme: String) -> UITestInputs {
        guard let found = try? Self.findTargets(project: project, scheme: scheme) else {
            return Self.everything(project: project)
        }

        return found
    }

    /// A fingerprint of every input's contents, and of the Xcode version (a new Xcode may list tests
    /// differently): equal fingerprints mean the same tests.
    ///
    /// It hashes contents because dates alone go wrong both ways: a git checkout can touch a file
    /// without changing it (a build for nothing), and a restored file can keep its old date (a
    /// change missed). Dates are only a shortcut, as in git: a file whose size and date both match
    /// `known` reuses its hash from there, so only changed files are read.
    public func fingerprint(xcodeVersion: String, known: [String: FileHash] = [:]) -> (fingerprint: String, hashes: [String: FileHash]) {
        var hashes: [String: FileHash] = [:]

        for file in self.allFiles() {
            let path = file.path

            guard let attributes = try? FileManager.default.attributesOfItem(atPath: path),
                  let size = attributes[.size] as? Int,
                  let modified = attributes[.modificationDate] as? Date else {
                continue
            }

            if let previous = known[path], previous.size == size, previous.modified == modified {
                hashes[path] = previous
                continue
            }

            guard let data = try? Data(contentsOf: file) else {
                continue
            }

            let digest = SHA256.hash(data: data).map { byte in
                return String(format: "%02x", byte)
            }.joined()
            hashes[path] = FileHash(size: size, modified: modified, hash: digest)
        }

        // Paths and hashes in a fixed order, so the same files always give the same fingerprint.
        var whole = SHA256()
        whole.update(data: Data(xcodeVersion.utf8))

        for path in hashes.keys.sorted() {
            whole.update(data: Data(path.utf8))
            whole.update(data: Data((hashes[path]?.hash ?? "").utf8))
        }

        let fingerprint = whole.finalize().map { byte in
            return String(format: "%02x", byte)
        }.joined()

        return (fingerprint, hashes)
    }

    /// Every file in a project's folder: what can decide whether its tests build at all.
    static func everything(project: URL) -> UITestInputs {
        return UITestInputs(files: [], folders: [project.deletingLastPathComponent()], isPrecise: false)
    }

    /// A quick stamp of the inputs' paths, sizes and dates, without reading them. It's only for
    /// noticing that something changed since a failure, where a needless retry does no harm.
    func stamp(xcodeVersion: String) -> String {
        var lines: [String] = []

        for file in self.allFiles() {
            let attributes = try? FileManager.default.attributesOfItem(atPath: file.path)
            let size = attributes?[.size] as? Int ?? 0
            let modified = (attributes?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
            lines.append("\(file.path)\n\(size)\n\(modified)")
        }

        let text = xcodeVersion + "\n" + lines.sorted().joined(separator: "\n")
        return SHA256.hash(data: Data(text.utf8)).map { byte in
            return String(format: "%02x", byte)
        }.joined()
    }

    /// The single files and every file in the folders (hidden files, build output and Xcode's own
    /// record of what each person has open left out; that last one changes all the time).
    func allFiles() -> [URL] {
        var all = self.files.filter { file in
            return FileManager.default.fileExists(atPath: file.path)
        }

        for folder in self.folders {
            let enumerator = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.isRegularFileKey],
                                                            options: [.skipsHiddenFiles])

            while let url = enumerator?.nextObject() as? URL {
                if ["build", "DerivedData", "Pods", ".build", "node_modules", "xcuserdata"].contains(url.lastPathComponent) {
                    enumerator?.skipDescendants()
                    continue
                }

                if (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true {
                    all.append(url.standardizedFileURL)
                }
            }
        }

        return all
    }

    // MARK: - Reading the project
    private static func findTargets(project: URL, scheme: String) throws -> UITestInputs {
        let isWorkspace = project.pathExtension.lowercased() == "xcworkspace"
        let projects = isWorkspace ? try Self.projects(workspace: project) : [project]

        guard let schemeFile = Self.schemeFile(named: scheme, in: [project] + projects) else {
            throw XcodeProjectError.listFailed("No scheme file for \(scheme).")
        }

        let parsed = try XCScheme(path: Path(schemeFile.path))
        var files = [schemeFile]
        var targets: [(name: String, container: URL)] = []
        let schemeContainer = Self.container(of: schemeFile)

        if let plans = parsed.testAction?.testPlans, !plans.isEmpty {
            for plan in plans {
                let planFile = Self.resolve(reference: plan.reference, from: schemeContainer)
                files.append(planFile)
                let data = try Data(contentsOf: planFile)
                let decoded = try JSONDecoder().decode(TestPlan.self, from: data)

                for entry in decoded.testTargets where entry.enabled != false {
                    targets.append((entry.target.name, Self.resolve(reference: entry.target.containerPath, from: planFile.deletingLastPathComponent())))
                }
            }
        } else {
            for testable in parsed.testAction?.testables ?? [] where !testable.skipped {
                let reference = testable.buildableReference
                targets.append((reference.blueprintName, Self.resolve(reference: reference.referencedContainer, from: schemeContainer)))
            }
        }

        var folders: [URL] = []
        var sources: [URL] = []

        for projectURL in Set(targets.map(\.container)) {
            let xcodeProject = try XcodeProj(path: Path(projectURL.path))
            let sourceRoot = Path(projectURL.deletingLastPathComponent().path)

            for projectFile in [XcodeProj.pbxprojPath(Path(projectURL.path)), XcodeProj.xcprojPath(Path(projectURL.path))] {
                files.append(URL(fileURLWithPath: projectFile.string))
            }

            for wanted in targets where wanted.container == projectURL {
                for target in xcodeProject.pbxproj.targets(named: wanted.name) {
                    for group in target.fileSystemSynchronizedGroups ?? [] {
                        if let path = try group.fullPath(sourceRoot: sourceRoot) {
                            folders.append(URL(fileURLWithPath: path.string))
                        }
                    }

                    for buildFile in try target.sourcesBuildPhase()?.files ?? [] {
                        if let path = try buildFile.file?.fullPath(sourceRoot: sourceRoot) {
                            sources.append(URL(fileURLWithPath: path.string))
                        }
                    }
                }
            }
        }

        return UITestInputs(files: files + sources, folders: folders, isPrecise: true)
    }

    /// The projects a workspace names.
    private static func projects(workspace: URL) throws -> [URL] {
        let parsed = try XCWorkspace(path: Path(workspace.path))
        let base = workspace.deletingLastPathComponent()

        func collect(elements: [XCWorkspaceDataElement]) -> [URL] {
            return elements.flatMap { element -> [URL] in
                switch element {
                case .file(let reference):
                    let url = base.appendingPathComponent(reference.location.path).standardizedFileURL
                    return url.pathExtension == "xcodeproj" ? [url] : []

                case .group(let group), .fileSystemSynchronizedGroup(let group):
                    return collect(elements: group.children)
                }
            }
        }

        return collect(elements: parsed.data.children)
    }

    /// The scheme's file: shared schemes first, then the user's own.
    private static func schemeFile(named scheme: String, in containers: [URL]) -> URL? {
        for container in containers {
            let shared = container.appendingPathComponent("xcshareddata/xcschemes/\(scheme).xcscheme")

            if FileManager.default.fileExists(atPath: shared.path) {
                return shared
            }

            let users = container.appendingPathComponent("xcuserdata")
            let folders = (try? FileManager.default.contentsOfDirectory(at: users, includingPropertiesForKeys: nil)) ?? []

            for folder in folders {
                let own = folder.appendingPathComponent("xcschemes/\(scheme).xcscheme")

                if FileManager.default.fileExists(atPath: own.path) {
                    return own
                }
            }
        }

        return nil
    }

    /// The project or workspace a scheme file belongs to.
    private static func container(of schemeFile: URL) -> URL {
        var url = schemeFile

        while !url.path.isEmpty && url.path != "/" && !AdeptFile.isXcodeProject(url: url) {
            url = url.deletingLastPathComponent()
        }

        return url
    }

    /// "container:App.xcodeproj" (relative to the folder holding the scheme's project) or
    /// "group:…"/"absolute:…" paths, as schemes and test plans write them.
    private static func resolve(reference: String, from base: URL) -> URL {
        let folder = AdeptFile.isXcodeProject(url: base) ? base.deletingLastPathComponent() : base
        let parts = reference.split(separator: ":", maxSplits: 1).map(String.init)
        let path = parts.count == 2 ? parts[1] : reference

        if parts.first == "absolute" {
            return URL(fileURLWithPath: path).standardizedFileURL
        }

        return folder.appendingPathComponent(path).standardizedFileURL
    }

    /// The parts of a test plan (`.xctestplan`, JSON) that say which targets it runs.
    private struct TestPlan: Decodable {
        let testTargets: [TestTarget]
    }

    private struct TestTarget: Decodable {
        let enabled: Bool?
        let target: Target
    }

    private struct Target: Decodable {
        let containerPath: String
        let name: String
    }
}

/// A file's size, modification date and content hash, so it's only read again when it changes.
public struct FileHash: Codable, Equatable, Sendable {
    public var size: Int
    public var modified: Date
    public var hash: String
}
