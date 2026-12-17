//
//  AndroidProjectManager.swift
//  Adept
//
//  Created on 12/17/26.
//

import Foundation

public enum AndroidProjectError: Error, CustomStringConvertible {
    case notAProject(URL)
    case noModule(String, available: [String])
    case noVariant(String, available: [String])
    case noTestApp(URL)

    public var description: String {
        switch self {
        case .notAProject(let url):
            return "\(url.path) isn't an Android project: there's no gradlew in it."

        case .noModule(let module, let available):
            return "The project has no module \(module) with instrumented tests. \(Self.list(title: "Modules", names: available))"

        case .noVariant(let variant, let available):
            return "There are no instrumented tests for the build variant \(variant). \(Self.list(title: "Variants", names: available))"

        case .noTestApp(let folder):
            return "Couldn't find the test app Gradle built in \(folder.path)/build."
        }
    }

    private static func list(title: String, names: [String]) -> String {
        return names.isEmpty ? "It has none." : "\(title): \(names.joined(separator: ", "))."
    }
}

/// Everything Adept knows about Android projects: which ones are in a folder, and their modules, build
/// variants and instrumented tests. It only reads them. It keeps no state, so it isn't a singleton.
/// Running a test is `InstrumentedTestRunner`'s job.
///
/// Gradle knows the modules and variants, and says so in under a second once it's running. It isn't
/// asked to list its tasks, the usual way to see variants, because that fails in some projects: it
/// sets up every task there is, and one that can't be is enough (seen with version 9.5.1 of the
/// Android plugin).
public struct AndroidProjectManager: Sendable {

    public init() {
    }

    /// Whether a folder is an Android project itself: it has a `gradlew`.
    public func isProject(url: URL) -> Bool {
        return Gradle.isProject(url: url)
    }

    /// The Android projects in a folder or the folders inside it, sorted by path.
    public func projects(in folder: URL) -> [URL] {
        let root = folder.standardizedFileURL

        if Gradle.isProject(url: root) {
            return [root]
        }

        let inside = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []

        return inside.filter { url in
            return Gradle.isProject(url: url)
        }.map { url in
            return url.standardizedFileURL
        }.sorted { first, second in
            return first.path.localizedStandardCompare(second.path) == .orderedAscending
        }
    }

    /// The project's modules that have instrumented tests, with their variants and tests.
    public func testModules(project: URL) async throws -> [AndroidTestModule] {
        guard Gradle.isProject(url: project) else {
            throw AndroidProjectError.notAProject(project)
        }

        let gradle = Gradle(project: project)
        let folders = Self.moduleFolders(output: try await gradle.run(arguments: ["projects"]), project: project)

        let modules = folders.map { path, folder in
            return AndroidTestModule(path: path, folder: folder, variants: [], tests: Self.tests(module: folder), isApp: false)
        }.filter { module in
            return !module.tests.isEmpty
        }

        guard !modules.isEmpty else {
            return []
        }

        // What running every module's tests would do, without doing it.
        let plan = try await gradle.run(arguments: ["--dry-run"] + modules.map { module in
            return "\(module.path):connectedAndroidTest"
        })

        return modules.map { module in
            return Self.module(module: module, plan: plan)
        }
    }

    /// The module with this path, which has to have tests for this variant.
    func testModule(project: URL, path: String, variant: String) async throws -> AndroidTestModule {
        let modules = try await self.testModules(project: project)

        guard let module = modules.first(where: { module in
            return module.path == path
        }) else {
            throw AndroidProjectError.noModule(path, available: modules.map(\.path))
        }

        guard module.variants.contains(variant) else {
            throw AndroidProjectError.noVariant(variant, available: module.variants)
        }

        return module
    }

    /// The ID of the test app Gradle last built for a variant, from the description it leaves beside it.
    func testAppID(module: AndroidTestModule, variant: String) throws -> String {
        let folder = module.folder.appendingPathComponent("build/outputs/apk/androidTest")
        let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)

        while let url = files?.nextObject() as? URL {
            guard url.lastPathComponent == "output-metadata.json", let data = try? Data(contentsOf: url),
                  let build = try? JSONDecoder().decode(BuiltApp.self, from: data), build.variantName == "\(variant)AndroidTest" else {
                continue
            }

            return build.applicationId
        }

        throw AndroidProjectError.noTestApp(module.folder)
    }

    // MARK: - Gradle's output
    /// The modules in `gradlew projects`: "project ':feature:login' - /feature/login", under
    /// "Project locations:". Gradle before 9 doesn't list locations, only names ("Project ':app'"),
    /// and then a module is where its name says, as it nearly always is.
    static func moduleFolders(output: String, project: URL) -> [(path: String, folder: URL)] {
        var folders: [String: String] = [:]

        for match in output.matches(of: /[Pp]roject '(:[^']+)'(?: - (\/\S.*))?/) {
            let path = String(match.1)
            let location = match.2.map(String.init)

            if let location, FileManager.default.fileExists(atPath: project.path + location) {
                folders[path] = location
            } else if folders[path] == nil {
                folders[path] = path.replacingOccurrences(of: ":", with: "/")
            }
        }

        return folders.sorted { first, second in
            return first.key < second.key
        }.map { path, location in
            return (path, URL(fileURLWithPath: project.path + location).standardizedFileURL)
        }
    }

    /// Adds what a dry run says about a module: there's a `connected…AndroidTest` task for each variant,
    /// and only an app gets packaged on its own.
    static func module(module: AndroidTestModule, plan: String) -> AndroidTestModule {
        var module = module
        let tasks = plan.split(separator: "\n").compactMap { line in
            return line.hasPrefix("\(module.path):") ? line.dropFirst(module.path.count + 1).split(separator: " ").first : nil
        }

        let names = tasks.compactMap { task in
            return task.wholeMatch(of: /connected(\w+)AndroidTest/).map { match in
                return String(match.1)
            }
        }

        module.variants = names.map { name in
            return name.prefix(1).lowercased() + name.dropFirst()
        }
        module.isApp = names.contains { name in
            return tasks.contains("package\(name)")
        }
        return module
    }

    /// The tests in a module's `src/androidTest` folder, and in the ones for single variants
    /// (`src/androidTestFree`), sorted by file.
    private static func tests(module: URL) -> [AndroidTest] {
        let sources = module.appendingPathComponent("src")
        let folders = (try? FileManager.default.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)) ?? []

        let files = folders.filter { folder in
            return folder.lastPathComponent.hasPrefix("androidTest")
        }.flatMap { folder in
            return FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)?.compactMap { file in
                return file as? URL
            } ?? []
        }

        return files.filter { file in
            return ["kt", "java"].contains(file.pathExtension)
        }.sorted { first, second in
            return first.path.localizedStandardCompare(second.path) == .orderedAscending
        }.flatMap { file in
            return AndroidTestFile.tests(source: (try? String(contentsOf: file, encoding: .utf8)) ?? "")
        }
    }

    private struct BuiltApp: Decodable {
        let applicationId: String
        let variantName: String
    }
}
