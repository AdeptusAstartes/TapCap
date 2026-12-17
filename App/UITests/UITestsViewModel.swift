//
//  UITestsViewModel.swift
//  Adept
//
//  Created on 12/16/26.
//

import AdeptCore
import Foundation

/// The UI tests that can be recorded: the Xcode projects in the open folder (or the project
/// opened), their schemes, and each scheme's tests. Listing needs the tests built for a simulator,
/// so the CLI saves each list with a fingerprint of the files that decide it and only builds when
/// one of them has changed. Those files are watched while the project is open, so an edit (or a
/// git checkout) refreshes the list.
@MainActor
@Observable
final class UITestsViewModel {

    struct Project: Equatable, Identifiable {

        enum ViewState: Equatable {
            case loadingSchemes
            case ready
            case listing
            case failed(message: String)
        }

        var url: URL
        var viewState: ViewState = .loadingSchemes
        var schemes: [String] = []

        /// The scheme whose tests are listed or about to be.
        var scheme: String?

        /// The scheme's tests, as "Target/Class/testMethod"; nil until listed.
        var tests: [String]?

        /// While listing: when the build began, and what it's doing now.
        var listingStarted: Date?
        var buildStep: String?

        var id: URL {
            return self.url
        }

        var name: String {
            return self.url.lastPathComponent
        }
    }

    private(set) var projects: [Project] = []

    /// The simulator tests are built for, to list them.
    private var udid: String?

    // Each project's watcher on the files that decide its tests.
    @ObservationIgnored private var watchers: [URL: FileWatcher] = [:]

    private let cliManager = CLIManager()

    /// Finds the projects in a folder (nil: none open) and loads their schemes.
    func load(folder: URL?) {
        let urls = folder.map { folder in
            return XCUITestRunner.projects(in: folder)
        } ?? []

        self.load(projects: urls)
    }

    /// Shows one project that was opened by itself.
    func load(project: URL) {
        self.load(projects: [project])
    }

    func choose(scheme: String, project: URL) {
        self.update(project: project) { entry in
            entry.scheme = scheme
            entry.tests = nil
        }

        Task {
            await self.listTests(project: project)
        }
    }

    /// The chosen simulator changed. The tests are the same on any simulator, so only projects
    /// whose tests couldn't be listed yet (they needed one) try again.
    func deviceChanged(udid: String?) {
        self.udid = udid

        for project in self.projects where project.tests == nil {
            Task {
                await self.listTests(project: project.url)
            }
        }
    }

    /// Lists a project's tests in its chosen scheme: the saved list if nothing that decides it has
    /// changed, otherwise built for the simulator.
    ///
    /// - Parameter refresh: build and list even if nothing has changed (Refresh Tests).
    func listTests(project: URL, refresh: Bool = false) async {
        guard let entry = self.projects.first(where: { entry in
            return entry.url == project
        }), let scheme = entry.scheme, entry.viewState != .listing, entry.viewState != .loadingSchemes else {
            return
        }

        let udid = self.udid

        self.update(project: project) { entry in
            entry.viewState = .listing
            entry.listingStarted = Date()
            entry.buildStep = nil
        }

        do {
            let (tests, watch) = try await self.cliManager.tests(project: project, scheme: scheme, udid: udid, refresh: refresh) { [weak self] step in
                self?.update(project: project) { entry in
                    entry.buildStep = step
                }
            }

            self.update(project: project) { entry in
                entry.tests = tests
                entry.viewState = .ready
            }

            self.watch(project: project, paths: watch)
        } catch {
            self.update(project: project) { entry in
                entry.viewState = .failed(message: String(describing: error))
            }
        }
    }

    private func load(projects urls: [URL]) {
        self.watchers = [:]
        self.projects = urls.map { url in
            return Project(url: url)
        }

        for url in urls {
            Task {
                await self.loadSchemes(project: url)
            }
        }
    }

    private func loadSchemes(project: URL) async {
        do {
            let schemes = try await self.cliManager.schemes(project: project)

            self.update(project: project) { entry in
                entry.schemes = schemes
                entry.scheme = schemes.first
                entry.viewState = .ready
            }

            await self.listTests(project: project)
        } catch {
            self.update(project: project) { entry in
                entry.viewState = .failed(message: String(describing: error))
            }
        }
    }

    /// Checks the list again whenever one of the files that decide it changes. The CLI compares
    /// contents, so a change that doesn't touch the tests (a file saved unchanged) builds nothing.
    private func watch(project: URL, paths: [URL]) {
        self.watchers[project] = FileWatcher(paths: paths) { [weak self] in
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
