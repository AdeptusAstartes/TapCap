//
//  AndroidProjectManager.swift
//  Adept
//
//  Created on 12/17/26.
//

import Foundation

public enum AndroidProjectError: Error, CustomStringConvertible {
    case notAProject(URL)
    case noVariant(String, module: String, available: [String])
    case noTestApp(URL)

    public var description: String {
        switch self {
        case .notAProject(let url):
            return "\(url.path) isn't an Android project with instrumented tests: it needs a gradlew, and a module with a src/androidTest folder."

        case .noVariant(let variant, let module, let available):
            let variants = available.isEmpty ? "It has none." : "Variants: \(available.joined(separator: ", "))."
            return "\(module) has no build variant \(variant) with instrumented tests. \(variants)"

        case .noTestApp(let folder):
            return "Couldn't find the test app Gradle built in \(folder.path)."
        }
    }
}

/// Everything Adept knows about Android projects: which ones are in a folder, and their modules, tests and
/// build variants. It keeps no state, so it isn't a singleton. Running a test is `InstrumentedTestRunner`'s job.
///
/// Projects, modules and tests come from the project's files alone. That relies on the Android standard:
/// instrumented tests are JUnit 4 functions marked `@Test`, in a module's `src/androidTest` folder, or
/// `src/androidTest<Variant>` for one variant.
///
/// Only Gradle knows the variants, and asking it runs the project's `gradlew` and build files. That's the
/// project's own code, so nothing here does it until it's asked about variants or a build: opening a
/// folder someone downloaded never runs any of it.
public struct AndroidProjectManager: Sendable {

    /// Folders with build products or other people's code, which can be huge.
    private static let skippedFolders: Set<String> = ["build", "node_modules"]

    public init() {
    }

    // MARK: - From the files
    /// Whether a folder is an Android project with instrumented tests.
    public func isProject(url: URL) -> Bool {
        return Gradle.isProject(url: url) && !Self.moduleFolders(project: url, limit: 1).isEmpty
    }

    /// The Android projects in a folder or the folders directly inside it, sorted by path.
    public func projects(in folder: URL) -> [URL] {
        let root = folder.standardizedFileURL

        if self.isProject(url: root) {
            return [root]
        }

        let inside = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []

        return inside.filter { url in
            return self.isProject(url: url)
        }.map { url in
            return url.standardizedFileURL
        }.sorted { first, second in
            return first.path.localizedStandardCompare(second.path) == .orderedAscending
        }
    }

    /// The project's modules that have instrumented tests, and the tests.
    public func modules(project: URL) -> [AndroidTestModule] {
        let root = project.standardizedFileURL

        return Self.moduleFolders(project: root).map { folder in
            let path = folder.path.dropFirst(root.path.count).replacingOccurrences(of: "/", with: ":")
            return AndroidTestModule(path: path.isEmpty ? ":" : path, folder: folder, tests: Self.tests(module: folder))
        }.filter { module in
            return !module.tests.isEmpty
        }
    }

    /// The folders in a project that have a `src/androidTest` (or one for a variant), sorted by path.
    ///
    /// - Parameter limit: stop after finding this many.
    private static func moduleFolders(project: URL, limit: Int = .max) -> [URL] {
        var found: [URL] = []
        let enumerator = FileManager.default.enumerator(at: project, includingPropertiesForKeys: [.isDirectoryKey], options: .skipsHiddenFiles)

        while found.count < limit, let url = enumerator?.nextObject() as? URL {
            guard (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else {
                continue
            }

            if Self.skippedFolders.contains(url.lastPathComponent) {
                enumerator?.skipDescendants()
            } else if url.lastPathComponent == "src" {
                let module = url.deletingLastPathComponent()
                enumerator?.skipDescendants()

                if !AndroidTestModule.testFolders(module: module).isEmpty {
                    found.append(module.standardizedFileURL)
                }
            }
        }

        return found.sorted { first, second in
            return first.path.localizedStandardCompare(second.path) == .orderedAscending
        }
    }

    /// The tests in a module's files, sorted by file.
    private static func tests(module: URL) -> [AndroidTest] {
        let folders = AndroidTestModule.testFolders(module: module)
        let classes = folders.map { folder in
            return Self.classes(folder: folder)
        }

        // Each folder's, with the others' there to inherit from.
        return zip(folders, classes).flatMap { folder, own in
            let ids = Set(own.map(\.id))

            return AndroidTestClass.tests(classes: own + classes.joined().filter { other in
                return !ids.contains(other.id)
            }).filter { test in
                return ids.contains(String(test.id.prefix { character in
                    return character != "#"
                }))
            }.map { test in
                return AndroidTest(id: test.id, onlyIn: AndroidTestModule.onlyIn(testFolder: folder))
            }
        }
    }

    private static func classes(folder: URL) -> [AndroidTestClass] {
        let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)?.compactMap { file in
            return file as? URL
        } ?? []

        return files.sorted { first, second in
            return first.path.localizedStandardCompare(second.path) == .orderedAscending
        }.flatMap { file in
            return AndroidTestFile(url: file)?.classes() ?? []
        }
    }

    // MARK: - From Gradle
    /// The builds a module's tests can run against: "debug", or "freeDebug" and "paidDebug". This runs the
    /// project's Gradle, which takes about a second once it's running and much longer the first time.
    ///
    /// Gradle isn't asked to list its tasks, the usual way to see variants, because that fails in some
    /// projects: it sets up every task there is, and one that can't be is enough (seen with version 9.5.1
    /// of the Android plugin). A dry run says what running the tests would do, which names each variant.
    public func variants(project: URL, module: String) async throws -> [String] {
        let plan = try await Gradle(project: project).run(arguments: ["--dry-run", Self.task(module: module, name: "connectedAndroidTest")])
        return Self.variants(plan: plan, module: module)
    }

    /// The Gradle tasks that build and install what a variant's tests need: the test app, and the app it
    /// tests. A library has no app; its tests run in their own.
    func installTasks(project: URL, module: String, variant: String) async throws -> [String] {
        let plan = try await Gradle(project: project).run(arguments: ["--dry-run", Self.task(module: module, name: "connectedAndroidTest")])
        let variants = Self.variants(plan: plan, module: module)

        guard variants.contains(variant) else {
            throw AndroidProjectError.noVariant(variant, module: module, available: variants)
        }

        return Self.installTasks(plan: plan, module: module, variant: variant)
    }

    /// The ID of the test app Gradle last built for a variant, from the description it leaves beside it.
    func testAppID(project: URL, module: String, variant: String) async throws -> String {
        let properties = try await Gradle(project: project).run(arguments: [Self.task(module: module, name: "properties")])

        guard let buildFolder = Self.buildFolder(properties: properties) else {
            throw AndroidProjectError.noTestApp(project)
        }

        let files = FileManager.default.enumerator(at: buildFolder.appendingPathComponent("outputs/apk/androidTest"), includingPropertiesForKeys: nil)

        while let url = files?.nextObject() as? URL {
            guard url.lastPathComponent == "output-metadata.json", let data = try? Data(contentsOf: url),
                  let build = try? JSONDecoder().decode(BuiltApp.self, from: data), build.variantName == "\(variant)AndroidTest" else {
                continue
            }

            return build.applicationId
        }

        throw AndroidProjectError.noTestApp(buildFolder)
    }

    /// The modules with their tests and variants together, for what still needs both at once.
    public func testModules(project: URL) async throws -> [AndroidTestModule] {
        var modules = self.modules(project: project)

        for index in modules.indices {
            modules[index].variants = try await self.variants(project: project, module: modules[index].path)
        }

        return modules
    }

    /// A module's task as Gradle takes it: ":app:properties". A project can be its own only module, ":".
    private static func task(module: String, name: String) -> String {
        return module.hasSuffix(":") ? module + name : "\(module):\(name)"
    }

    /// The variants in a dry run of a module's tests: there's a task for each, ":app:connectedFreeDebugAndroidTest".
    static func variants(plan: String, module: String) -> [String] {
        return Self.tasks(plan: plan, module: module).compactMap { task in
            guard let name = task.wholeMatch(of: /connected(\w+)AndroidTest/)?.1 else {
                return nil
            }

            return name.prefix(1).lowercased() + name.dropFirst()
        }
    }

    /// Only an app gets packaged beside its tests, so that's what tells one from a library.
    static func installTasks(plan: String, module: String, variant: String) -> [String] {
        let name = AndroidTestModule.taskName(variant: variant)
        let tests = Self.task(module: module, name: "install\(name)AndroidTest")
        let isApp = Self.tasks(plan: plan, module: module).contains("package\(name)")
        return isApp ? [Self.task(module: module, name: "install\(name)"), tests] : [tests]
    }

    /// A module's tasks in a dry run, which prints one a line: ":app:packageDebug SKIPPED".
    private static func tasks(plan: String, module: String) -> [String] {
        let prefix = Self.task(module: module, name: "")

        return plan.split(separator: "\n").compactMap { line in
            guard line.hasPrefix(prefix), let task = line.dropFirst(prefix.count).split(separator: " ").first, !task.contains(":") else {
                return nil
            }

            return String(task)
        }
    }

    /// Where a module builds to, in `gradlew properties`: "buildDir: /Users/…/app/build".
    static func buildFolder(properties: String) -> URL? {
        return properties.firstMatch(of: /(?m)^buildDir: (\/.+)$/).map { match in
            return URL(fileURLWithPath: String(match.1))
        }
    }

    private struct BuiltApp: Decodable {
        let applicationId: String
        let variantName: String
    }
}
