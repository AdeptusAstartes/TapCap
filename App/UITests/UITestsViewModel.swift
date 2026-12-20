//
//  UITestsViewModel.swift
//  TapCap
//
//  Created on 12/16/26.
//

import TapCapCore
import Foundation

/// The UI tests that can be recorded: the Xcode projects in the open folder (or the project
/// opened), their schemes, and each scheme's tests. The managers do the work: `XcodeProjectManager`
/// finds projects and decides, through the CLI, whether a list has to be built again, and
/// `FileWatcher` says when the files that decide a list change. How that stays accurate without
/// building all the time is in TapCapCore's XcodeProjects/README.md.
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

        /// Whether there's a scheme menu: only when there's a choice.
        var showsSchemes: Bool {
            return self.schemes.count > 1
        }

        /// The sidebar's rows (each test, and each class and target as a whole): nil until there's a
        /// scheme and its list, empty when the scheme has no tests.
        var choices: [UITestChoice]? {
            guard self.scheme != nil, let tests = self.tests else {
                return nil
            }

            return UITestChoice.choices(tests: tests)
        }
    }

    private(set) var projects: [Project] = []

    /// The simulator tests are built for, to list them.
    private var udid: String?

    // Each project's watcher on the files that decide its tests.
    @ObservationIgnored private var watchers: [URL: FileWatcher] = [:]

    // Projects whose tests are being checked: usually only a look at the saved list, which the
    // view doesn't show; its state is `.listing` once there's a build.
    @ObservationIgnored private var checking: Set<URL> = []

    // For each project, whether changes to its files mean checking again.
    @ObservationIgnored private var followUps: [URL: TestListFollowUps] = [:]

    private let cliManager = CLIManager()

    func choose(scheme: String, project: URL) {
        self.update(project: project) { entry in
            entry.scheme = scheme
            entry.tests = nil
        }

        Task {
            await self.listTests(project: project)
        }
    }

    /// The simulator to build for may have changed. The tests are the same on any simulator, so only projects
    /// whose tests couldn't be listed yet (they needed one) try again.
    func deviceChanged(udid: String?) {
        guard udid != self.udid else {
            return
        }

        self.udid = udid

        for project in self.projects where project.tests == nil {
            self.mayHaveChanged(project: project.url)
        }
    }

    /// Lists a project's tests in its chosen scheme: the saved list if nothing that decides it has
    /// changed, otherwise built for the simulator. Files that change meanwhile lead to another
    /// check afterwards, whether or not the tests could be listed.
    ///
    /// - Parameters:
    ///   - refresh: build and list even if nothing has changed (Refresh Tests).
    ///   - keepFailure: a check nobody asked for, which doesn't build a broken project again
    ///     unless something in it has changed.
    func listTests(project: URL, refresh: Bool = false, keepFailure: Bool = false) async {
        guard let entry = self.entry(project: project), let scheme = entry.scheme,
              entry.viewState != .loadingSchemes, !self.checking.contains(project) else {
            return
        }

        // Taken first, so no change falls between reading the files and watching them.
        let start = FileWatcher.now
        self.checking.insert(project)
        let result: Result<[String], Error>

        do {
            result = .success(try await self.cliManager.tests(project: project, scheme: scheme, udid: self.udid,
                                                             refresh: refresh, keepFailure: keepFailure) { [weak self] event in
                self?.show(progress: event, project: project, since: start)
            })
        } catch {
            result = .failure(error)
        }

        self.checking.remove(project)

        // Another scheme was chosen meanwhile: these are the wrong tests.
        guard self.entry(project: project)?.scheme == scheme else {
            await self.listTests(project: project)
            return
        }

        self.update(project: project) { entry in
            switch result {
            case .success(let tests):
                entry.tests = tests
                entry.viewState = .ready

            case .failure(let error):
                entry.viewState = .failed(message: String(describing: error))
            }
        }

        if self.followUps[project, default: TestListFollowUps()].finished() {
            await self.listTests(project: project, keepFailure: true)
        }
    }

    private func show(progress event: CommandEvent, project: URL, since start: FileWatcher.Moment) {
        switch event {
        case .watch(let paths):
            self.watch(project: project, paths: paths, since: start)

        case .building:
            self.update(project: project) { entry in
                entry.viewState = .listing
                entry.listingStarted = Date()
                entry.buildStep = nil
            }

        case .buildStep(let step):
            self.update(project: project) { entry in
                entry.buildStep = step
            }

        default:
            break
        }
    }

    /// Shows these projects (none: no project with UI tests is open) and loads their schemes.
    func load(projects urls: [URL]) {
        self.watchers = [:]
        self.followUps = [:]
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

    /// Checks the tests again whenever one of these files or folders changes. The CLI compares
    /// contents, so a change that doesn't touch the tests (a file saved unchanged) builds nothing.
    private func watch(project: URL, paths: [URL], since start: FileWatcher.Moment) {
        guard self.entry(project: project) != nil else {
            return
        }

        self.watchers[project] = FileWatcher(paths: paths, since: start) { [weak self] in
            self?.mayHaveChanged(project: project)
        }
    }

    /// Something that may change a project's tests happened: check them now, or once the check
    /// under way is done.
    private func mayHaveChanged(project: URL) {
        let isChecking = self.checking.contains(project)

        guard self.followUps[project, default: TestListFollowUps()].changed(isListing: isChecking) else {
            return
        }

        Task {
            await self.listTests(project: project, keepFailure: true)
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
