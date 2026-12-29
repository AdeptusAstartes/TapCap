//
//  TestTools.swift
//  TapCap
//
//  Created on 12/22/26.
//

import TapCapCore
import Foundation
import MCP

/// The tools that find what can be recorded, and on what.
enum TestTools {
    struct TestsArguments: Decodable, Sendable {
        var project: String
        var scheme: String?
        var device: String?
    }

    static func add(to server: Server, jobs: JobManager) async {
        await server.addTool(Tool(
            name: "list_devices",
            description: "List the iOS simulators and Android emulators that are running, with their IDs. TapCap records on one of these and doesn't start any itself.",
            title: "List running devices",
            annotations: [.readOnly]
        )) { arguments, context in
            return try await MCPServer.answer { output in
                return try await self.devices()
            }
        }

        // Some agents can only see the project's folder, so they can't look for Maestro themselves.
        await server.addTool(Tool(
            name: "check_maestro",
            description: "Check whether Maestro is installed on this Mac. TapCap needs it to record a Maestro flow, and doesn't install it.",
            title: "Check for Maestro",
            annotations: [.readOnly]
        )) { arguments, context in
            return try await MCPServer.answer { output in
                return "Maestro \(try await Maestro.version()) is installed, at \(try Maestro.executable())."
            }
        }

        await server.addTool(Tool(
            name: "list_tests",
            description: """
            List what can be recorded in a folder or project: Maestro flows, the schemes and UI tests of an Xcode project, \
            and Android UI tests. Give a folder to see what's in it, then a project it lists. For an Xcode project, give \
            the scheme to list its tests, which can take a build.
            """,
            inputSchema: MCPServer.schema(properties: [
                "project": MCPServer.text(description: "The full path of a folder, an .xcodeproj or .xcworkspace, or an Android project's folder."),
                "scheme": MCPServer.text(description: "For an Xcode project: the scheme whose tests to list. Without it, its schemes are listed."),
                "device": MCPServer.text(description: "For an Xcode project: the ID of the simulator to build for, if more than one is running.")
            ], required: ["project"]),
            title: "List tests",
            annotations: [.nonDestructive]
        ), arguments: TestsArguments.self) { arguments, context in
            return try await MCPServer.answer { output in
                let project = URL(argument: arguments.project)

                guard FileManager.default.fileExists(atPath: project.path) else {
                    throw TapCapFileError.notFound(project)
                }

                return try await jobs.start(title: "listing the tests in \(project.lastPathComponent)") { job in
                    return try await self.tests(project: project, arguments: arguments, job: job)
                }.wait()
            }
        }
    }

    private static func devices() async throws -> String {
        let devices = try await DeviceManager().runningDevices()

        if devices.isEmpty {
            return "No simulator or emulator is running. The person has to start one."
        }

        return devices.map { device in
            return "\(device.name) (\(device.platform.deviceKind)), ID \(device.id)"
        }.joined(separator: "\n")
    }

    private static func tests(project: URL, arguments: TestsArguments, job: Job) async throws -> String {
        if AndroidProjectManager().isProject(url: project) {
            return try await self.androidTests(project: project)
        }

        guard TapCapFile.isXcodeProject(url: project) else {
            return self.contents(folder: project)
        }

        guard let scheme = arguments.scheme else {
            let schemes = try await XcodeProjectManager().schemes(project: project)
            return "Schemes. Give one as scheme to list its tests:\n\(schemes.joined(separator: "\n"))"
        }

        // The simulator is only needed when the tests have to be built.
        let result = try await XcodeProjectManager().testList(project: project, scheme: scheme, refresh: false, device: {
            job.report(step: "Building")

            return try await Choosing.device(id: arguments.device, platforms: [.iOS], output: Output { text in
                job.report(warning: text)
            })
        }, watch: { urls in
        }, step: { step in
            job.report(step: step)
        })

        return result.tests.isEmpty ? "\(scheme) has no UI tests." : result.tests.joined(separator: "\n")
    }

    /// Each module's build variants, with their tests.
    private static func androidTests(project: URL) async throws -> String {
        let manager = AndroidProjectManager()
        var lines: [String] = []

        for module in manager.modules(project: project) {
            for variant in try await manager.variants(project: project, module: module.path) {
                lines.append("module \(module.path), variant \(variant)")
                lines += module.tests(variant: variant).map { test in
                    return "  \(test.id)"
                }
            }
        }

        return lines.isEmpty ? "No Android UI tests were found." : lines.joined(separator: "\n")
    }

    private static func contents(folder: URL) -> String {
        let contents = ProjectContents.find(in: folder)
        let sections = [
            ("Maestro flows", contents.workspaces.flatMap(\.allFlows)),
            ("Xcode projects with UI tests", contents.xcodeProjects),
            ("Android projects", contents.androidProjects)
        ]
        let lines = sections.filter { section in
            return !section.1.isEmpty
        }.flatMap { title, urls in
            return ["\(title):"] + urls.map { url in
                return "  \(url.path)"
            }
        }

        return lines.isEmpty ? "Nothing TapCap can record was found in \(folder.path) or the folders directly inside it." : lines.joined(separator: "\n")
    }
}
