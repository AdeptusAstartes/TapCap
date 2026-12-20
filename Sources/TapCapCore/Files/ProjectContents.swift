//
//  ProjectContents.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

/// What there is to record in something that was opened. It's found by reading files only: nothing is built,
/// and nothing from the project is run.
public struct ProjectContents: Equatable, Sendable {

    /// The folders of Maestro flows.
    public var workspaces: [MaestroWorkspace] = []

    /// The Xcode projects and workspaces with UI tests.
    public var xcodeProjects: [URL] = []
    public var androidProjects: [URL] = []

    /// What can run something here. With more than one, the person chooses, and only that kind is loaded.
    public var runners: [RunnerKind] = []

    public init() {
    }

    /// Looks in a folder and the folders directly inside it. An Xcode project or a flow is taken as it is.
    public static func find(in project: URL) -> ProjectContents {
        var contents = ProjectContents()

        if TapCapFile.isFlow(url: project) {
            contents.runners = [.maestro]
            return contents
        }

        if TapCapFile.isXcodeProject(url: project) {
            contents.xcodeProjects = [project]
            contents.runners = [.xcuitest]
            return contents
        }

        let xcodeProjectManager = XcodeProjectManager()
        contents.workspaces = MaestroWorkspace.find(in: project)
        contents.xcodeProjects = xcodeProjectManager.projects(in: project).filter { url in
            return xcodeProjectManager.hasUITests(project: url)
        }
        contents.androidProjects = AndroidProjectManager().projects(in: project)

        if !contents.workspaces.isEmpty {
            contents.runners.append(.maestro)
        }

        if !contents.xcodeProjects.isEmpty {
            contents.runners.append(.xcuitest)
        }

        if !contents.androidProjects.isEmpty {
            contents.runners.append(.instrumented)
        }

        return contents
    }
}
