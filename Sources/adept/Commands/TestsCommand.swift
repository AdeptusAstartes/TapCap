//
//  TestsCommand.swift
//  Adept
//
//  Created on 12/17/26.
//

import AdeptCore
import ArgumentParser
import Foundation

struct TestsCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "tests",
        abstract: "List an Xcode project's schemes, or a scheme's tests.",
        discussion: "Listing a scheme's tests builds them for a booted simulator first, as Xcode does."
    )

    @Argument(help: "An Xcode project (.xcodeproj) or workspace (.xcworkspace).")
    var project: String

    @Option(help: "The scheme whose tests to list. Without it, the schemes are listed.")
    var scheme: String?

    @Flag(help: "Build and list the tests even if nothing that decides them has changed.")
    var refresh = false

    /// If listing failed last time and nothing has changed, fail the same way without building.
    /// The app passes this when it checks by itself after files change.
    @Flag(help: .hidden)
    var keepFailure = false

    /// The simulator to build for, by UDID. The app passes this.
    @Option(help: .hidden)
    var device: String?

    @OptionGroup
    var options: AppOptions

    func run() async throws {
        let output = Output(json: self.options.json)

        try await perform(output: output) {
            let url = URL(argument: self.project)

            guard AdeptFile.isXcodeProject(url: url), FileManager.default.fileExists(atPath: url.path) else {
                throw AdeptFileError.notAFlow(url)
            }

            if let scheme = self.scheme {
                try await self.listTests(project: url, scheme: scheme, output: output)
            } else {
                try await self.listSchemes(project: url, output: output)
            }
        }
    }

    private func listSchemes(project: URL, output: Output) async throws {
        let schemes = try await XcodeProjectManager().schemes(project: project)
        output.emit(event: .schemes(schemes))

        for scheme in schemes {
            output.say(text: scheme)
        }
    }

    private func listTests(project: URL, scheme: String, output: Output) async throws {

        // The simulator is only needed (and asked for) when the tests have to be built.
        let result = try await XcodeProjectManager().testList(project: project, scheme: scheme, refresh: self.refresh, keepFailure: self.keepFailure, device: {
            let device = try await Choosing.device(udid: self.device, output: output)
            output.emit(event: .building)
            output.say(text: "Building \(scheme) for \(device.name)…")
            return device
        }, watch: { urls in
            output.emit(event: .watch(urls))
        }, step: { step in
            output.emit(event: .buildStep(step))
        })

        output.emit(event: .tests(result.tests))

        for test in result.tests {
            output.say(text: test)
        }

        if result.wasSaved {
            output.say(text: "(Nothing that decides \(scheme)'s tests has changed since they were last listed, so nothing was built. --refresh builds anyway.)")
        }
    }
}
