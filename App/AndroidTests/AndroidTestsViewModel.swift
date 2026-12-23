//
//  AndroidTestsViewModel.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import Foundation

/// The Android tests that can be recorded: the open Android projects, and their modules, build variants, and
/// tests. Modules and tests are read from the project's files, again whenever a test file changes. Only
/// Gradle knows the variants, so it's asked once for each module that's shown.
@MainActor
@Observable
final class AndroidTestsViewModel {

    struct Project: Equatable, Identifiable {

        /// What's known of a module's build variants.
        enum Variants: Equatable {
            case loading
            case ready([String])
            case failed(message: String)
        }

        var url: URL

        /// The modules with tests; nil until they've been read.
        var modules: [AndroidTestModule]?

        /// The chosen module, by its path.
        var modulePath: String?

        /// The build variant to test.
        var variant: String?

        /// The variants of the modules that have been shown, by the module's path.
        var variants: [String: Variants] = [:]

        var id: URL {
            return self.url
        }

        var name: String {
            return self.url.lastPathComponent
        }

        var module: AndroidTestModule? {
            return self.modules?.first { module in
                return module.path == self.modulePath
            }
        }

        /// The chosen module's variants.
        var moduleVariants: Variants? {
            return self.modulePath.flatMap { path in
                return self.variants[path]
            }
        }

        /// The tests in the chosen variant. Until there is one, every variant's.
        var tests: [AndroidTest] {
            guard let module = self.module else {
                return []
            }

            return self.variant.map(module.tests(variant:)) ?? module.tests
        }

        /// Whether there's a module menu: only when there's a choice.
        var showsModules: Bool {
            return (self.modules?.count ?? 0) > 1
        }

        /// Whether there's a variant menu: only once the module's variants are known, and there's a choice.
        var showsVariants: Bool {
            guard case .ready(let variants) = self.moduleVariants else {
                return false
            }

            return variants.count > 1
        }

        /// The sidebar's rows (each test, and each class as a whole): nil while no module is chosen,
        /// which means the project has no UI tests once its modules are read.
        var choices: [AndroidTestChoice]? {
            guard self.module != nil else {
                return nil
            }

            return AndroidTestChoice.choices(tests: self.tests)
        }
    }

    private(set) var projects: [Project] = []

    // Each project's watcher on its tests' folders.
    @ObservationIgnored private var watchers: [URL: FileWatcher] = [:]

    /// Shows these projects (none: no Android project is open) and lists their tests.
    func load(projects urls: [URL]) {
        self.watchers = [:]
        self.projects = urls.map { url in
            return Project(url: url)
        }

        for project in self.projects {
            Task {
                await self.listTests(project: project.url)
            }
        }
    }

    /// Reads a project's modules and tests again. What was chosen stays chosen if it's still there.
    ///
    /// - Parameter refresh: ask Gradle for the variants again too (Refresh Tests).
    func listTests(project: URL, refresh: Bool = false) async {

        // Taken first, so no change falls between reading the files and watching them.
        let start = FileWatcher.now
        let modules = await self.readModules(project: project)

        self.update(project: project) { entry in
            entry.modules = modules

            if refresh {
                entry.variants = [:]
            }

            if entry.module == nil {
                entry.modulePath = modules.first?.path
                entry.variant = nil
            }
        }

        self.watch(project: project, modules: modules, since: start)
        await self.loadVariants(project: project)
    }

    func choose(module: String, project: URL) {
        self.update(project: project) { entry in
            entry.modulePath = module
            entry.variant = nil
        }

        Task {
            await self.loadVariants(project: project)
        }
    }

    func choose(variant: String, project: URL) {
        self.update(project: project) { entry in
            entry.variant = variant
        }
    }

    /// Off the main actor: a big project has a lot of files.
    @concurrent
    nonisolated private func readModules(project: URL) async -> [AndroidTestModule] {
        return AndroidProjectManager().modules(project: project)
    }

    /// Finds the chosen module's variants, unless they're known already or on their way.
    private func loadVariants(project: URL) async {
        guard let entry = self.entry(project: project), let module = entry.modulePath else {
            return
        }

        if entry.moduleVariants == nil {
            self.update(project: project) { entry in
                entry.variants[module] = .loading
            }

            let variants: Project.Variants

            do {
                variants = .ready(try await AndroidProjectManager().variants(project: project, module: module))
            } catch {
                variants = .failed(message: String(describing: error))
            }

            self.update(project: project) { entry in
                entry.variants[module] = variants
            }
        }

        self.chooseVariantIfNeeded(project: project)
    }

    /// With no variant chosen, or one the module doesn't have, its first is chosen.
    private func chooseVariantIfNeeded(project: URL) {
        self.update(project: project) { entry in
            guard case .ready(let variants) = entry.moduleVariants else {
                return
            }

            let isKnown = entry.variant.map(variants.contains) ?? false
            entry.variant = isKnown ? entry.variant : variants.first
        }
    }

    private func watch(project: URL, modules: [AndroidTestModule], since start: FileWatcher.Moment) {
        guard self.entry(project: project) != nil else {
            return
        }

        self.watchers[project] = FileWatcher(paths: modules.flatMap(\.testFolders), since: start) { [weak self] in
            Task {
                await self?.listTests(project: project)
            }
        }
    }

    private func entry(project: URL) -> Project? {
        return self.projects.first { entry in
            return entry.url == project
        }
    }

    private func update(project: URL, change: (inout Project) -> Void) {
        guard let index = self.projects.firstIndex(where: { entry in
            return entry.url == project
        }) else {
            return
        }

        change(&self.projects[index])
    }
}
