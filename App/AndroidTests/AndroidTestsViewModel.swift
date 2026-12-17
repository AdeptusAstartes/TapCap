//
//  AndroidTestsViewModel.swift
//  Adept
//
//  Created on 12/17/26.
//

import AdeptCore
import Foundation

/// The Android tests that can be recorded: the Android projects in the open folder, and the tests and
/// build variants of their modules. `AndroidProjectManager` reads them, which builds nothing, so they're
/// simply read again when a test file changes.
@MainActor
@Observable
final class AndroidTestsViewModel {

    struct Project: Equatable, Identifiable {

        enum ViewState: Equatable {
            case loading
            case ready
            case failed(message: String)
        }

        var url: URL
        var viewState: ViewState = .loading
        var modules: [AndroidTestModule] = []

        /// The chosen module, by its path.
        var modulePath: String?

        /// The build variant to test.
        var variant: String?

        var id: URL {
            return self.url
        }

        var name: String {
            return self.url.lastPathComponent
        }

        var module: AndroidTestModule? {
            return self.modules.first { module in
                return module.path == self.modulePath
            }
        }
    }

    private(set) var projects: [Project] = []

    // Each project's watcher on its tests' folders.
    @ObservationIgnored private var watchers: [URL: FileWatcher] = [:]

    private let androidProjectManager = AndroidProjectManager()

    /// Finds the projects in a folder (nil: none open) and lists their tests.
    func load(folder: URL?) {
        self.watchers = [:]
        self.projects = (folder.map { folder in
            return self.androidProjectManager.projects(in: folder)
        } ?? []).map { url in
            return Project(url: url)
        }

        for project in self.projects {
            Task {
                await self.listTests(project: project.url)
            }
        }
    }

    /// Reads a project's modules and tests again. What was chosen stays chosen if it's still there.
    func listTests(project: URL) async {
        self.update(project: project) { entry in
            entry.viewState = .loading
        }

        // Taken first, so no change falls between reading the files and watching them.
        let start = FileWatcher.now

        do {
            let modules = try await self.androidProjectManager.testModules(project: project)

            self.update(project: project) { entry in
                entry.modules = modules
                entry.viewState = .ready
                Self.chooseIfNeeded(entry: &entry)
            }

            self.watch(project: project, modules: modules, since: start)
        } catch {
            self.update(project: project) { entry in
                entry.viewState = .failed(message: String(describing: error))
            }
        }
    }

    func choose(module: String, project: URL) {
        self.update(project: project) { entry in
            entry.modulePath = module
            Self.chooseIfNeeded(entry: &entry)
        }
    }

    func choose(variant: String, project: URL) {
        self.update(project: project) { entry in
            entry.variant = variant
        }
    }

    /// With no module or variant chosen, or one that's gone, the first is chosen.
    private static func chooseIfNeeded(entry: inout Project) {
        if entry.module == nil {
            entry.modulePath = entry.modules.first?.path
        }

        let variants = entry.module?.variants ?? []

        if !variants.contains(where: { variant in
            return variant == entry.variant
        }) {
            entry.variant = variants.first
        }
    }

    private func watch(project: URL, modules: [AndroidTestModule], since start: FileWatcher.Moment) {
        let isOpen = self.projects.contains { entry in
            return entry.url == project
        }

        guard isOpen else {
            return
        }

        self.watchers[project] = FileWatcher(paths: modules.flatMap(\.testFolders), since: start) { [weak self] in
            Task {
                await self?.listTests(project: project)
            }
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
