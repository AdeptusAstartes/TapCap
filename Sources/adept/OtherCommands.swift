//
//  OtherCommands.swift
//  Adept
//
//  Created on 12/15/26.
//

import AdeptCore
import ArgumentParser
import Foundation

struct OverlayCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "overlay",
        abstract: "Draw a take's touches again, with the Adept file's current style.",
        discussion: "Rewrites touch-overlay.mov and combined.mp4. With no take, the newest take of the last Adept file used."
    )

    @Argument(help: "A take folder, or an Adept file or flow (for its newest take).")
    var take: String?

    @OptionGroup
    var options: AppOptions

    func run() async throws {
        let output = Output(json: self.options.json)

        try await perform(output: output) {
            let take = try self.chooseTake(output: output)
            let (settings, warning) = TakeExporter.settings(of: take)

            if let warning {
                output.warn(text: warning)
            }

            if take.record.driverLog.map({ path in
                return !FileManager.default.fileExists(atPath: path)
            }) ?? true {
                output.warn(text: "Maestro's driver log for this take is gone (Maestro deletes its output after 14 days), so the touches saved with the take are used.")
            }

            let renderer = try makeRenderer()
            output.say(text: "Take: \(take.folder.path)")

            try await TakeExporter.export(take: take, settings: settings, renderer: renderer) { fraction in
                output.progress(label: "Rendering", fraction: fraction)
            }

            output.endProgress()

            if output.json {
                output.emit(event: JSONEvent(event: "result", take: take.folder.path, files: [take.touchOverlayURL.path, take.combinedURL.path]))
            } else {
                output.say(text: "Wrote \(take.touchOverlayURL.lastPathComponent) and \(take.combinedURL.lastPathComponent).")
            }
        }
    }

    private func chooseTake(output: Output) throws -> Take {
        if let argument = self.take {
            let url = URL(fileURLWithPath: NSString(string: argument).expandingTildeInPath).standardizedFileURL
            var isFolder: ObjCBool = false

            if FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder) && isFolder.boolValue {
                return try Take.load(folder: url)
            }
        }

        let file = try Choosing.adeptFile(argument: self.take, create: false, output: output)

        guard let newest = Take.list(in: file.takesFolderURL).first else {
            throw TakeError.noTakes(file.takesFolderURL)
        }

        return newest
    }
}

struct ListCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "list",
        abstract: "List an Adept file's takes, newest first."
    )

    @Argument(help: "A Maestro flow (.yaml) or an Adept file (.adept.json). Defaults to the last one used.")
    var file: String?

    @OptionGroup
    var options: AppOptions

    func run() async throws {
        let output = Output(json: self.options.json)

        try await perform(output: output) {
            let file = try Choosing.adeptFile(argument: self.file, create: false, output: output)
            let (takes, unreadable) = Take.scan(folder: file.takesFolderURL)

            if output.json {
                let list = takes.map { take in
                    return JSONTake(folder: take.folder.path, recordingStart: take.record.recordingStart, device: take.record.device.name,
                                    passed: take.record.passed, touches: take.record.touches.count, exported: take.isExported,
                                    exportedSettings: take.record.exportedSettings)
                }
                let unreadableList = unreadable.map { take in
                    return JSONUnreadableTake(folder: take.folder.path, reason: take.reason)
                }
                output.emit(event: JSONEvent(event: "takes", takes: list, unreadableTakes: unreadableList))
                return
            }

            if takes.isEmpty && unreadable.isEmpty {
                output.say(text: "No takes yet in \(file.takesFolderURL.path).")
                return
            }

            output.say(text: file.takesFolderURL.path)

            for take in takes {
                let result = take.record.passed.map { passed in
                    return passed ? "passed" : "failed"
                } ?? "stopped"
                let exported = take.isExported ? "" : "  (not exported)"
                output.say(text: "  \(take.name)  \(take.record.device.name)  \(result)  \(take.record.touches.count) touches\(exported)")
            }

            for take in unreadable {
                output.say(text: "  \(take.name)  can't be read: \(take.reason)")
            }
        }
    }
}

struct DeleteCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "delete",
        abstract: "Move takes to the Trash.",
        discussion: "Each whole take folder goes to the Trash, so it can be put back from the Finder."
    )

    @Argument(help: "One or more take folders.")
    var takes: [String]

    @OptionGroup
    var options: AppOptions

    func run() async throws {
        let output = Output(json: self.options.json)

        try await perform(output: output) {
            let folders = self.takes.map { take in
                return URL(fileURLWithPath: NSString(string: take).expandingTildeInPath).standardizedFileURL
            }

            // Works on a take that can't be read too, so it can always be cleared away.
            for folder in folders {
                try Take.moveToTrash(folder: folder)

                if !output.json {
                    output.say(text: "Moved \(folder.lastPathComponent) to the Trash.")
                }
            }

            if output.json {
                output.emit(event: JSONEvent(event: "result", files: folders.map { folder in
                    return folder.path
                }))
            }
        }
    }
}

struct EditCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "edit",
        abstract: "Open an Adept file in your editor, creating it if it's missing.",
        discussion: "Uses $VISUAL or $EDITOR, or the default app for JSON files."
    )

    @Argument(help: "A Maestro flow (.yaml) or an Adept file (.adept.json). Defaults to the last one used.")
    var file: String?

    func run() async throws {
        let output = Output(json: false)

        try await perform(output: output) {
            let file = try Choosing.adeptFile(argument: self.file, create: true, output: output)
            Choosing.remember(file: file)

            let environment = ProcessInfo.processInfo.environment
            let editor = environment["VISUAL"] ?? environment["EDITOR"]
            let process = Process()

            if let editor, !editor.isEmpty {

                // Through the shell, so an editor with arguments ("code --wait") works.
                process.executableURL = URL(fileURLWithPath: "/bin/sh")
                process.arguments = ["-c", "\(editor) \"$1\"", "sh", file.url.path]
            } else {
                process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
                process.arguments = [file.url.path]
            }

            // Waits through a termination handler: waitUntilExit() can miss the exit when
            // called from async code.
            let exited = AsyncStream<Void>.makeStream()
            process.terminationHandler = { finished in
                exited.continuation.finish()
            }

            try process.run()

            for await _ in exited.stream {
            }
        }
    }
}

struct ShowCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "show",
        abstract: "Print the settings in use and the file they come from."
    )

    @Argument(help: "A Maestro flow (.yaml) or an Adept file (.adept.json). Defaults to the last one used.")
    var file: String?

    func run() async throws {
        let output = Output(json: false)

        try await perform(output: output) {
            let file = try Choosing.adeptFile(argument: self.file, create: false, output: output)
            output.say(text: "# \(file.url.path)")
            switch file.settings.runner {
            case .maestro:
                output.say(text: "# Flow: \(file.flowURL.path)")

            case .xcuitest:
                output.say(text: "# UI test: \(file.settings.test) (scheme \(file.settings.scheme) in \(file.projectURL.path))")

            case .manual:
                output.say(text: "# Recorded by hand in the Simulator")
            }

            output.say(text: "# Takes: \(file.takesFolderURL.path)")
            output.say(text: String(decoding: try file.encoded(), as: UTF8.self))
        }
    }
}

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
            let url = URL(fileURLWithPath: NSString(string: self.project).expandingTildeInPath).standardizedFileURL

            guard AdeptFile.isXcodeProject(url: url), FileManager.default.fileExists(atPath: url.path) else {
                throw AdeptFileError.notAFlow(url)
            }

            guard let scheme = self.scheme else {
                let schemes = try await XcodeProjectManager().schemes(project: url)

                if output.json {
                    output.emit(event: JSONEvent(event: "tests", schemes: schemes))
                } else {
                    for scheme in schemes {
                        output.say(text: scheme)
                    }
                }

                return
            }

            // The simulator is only needed (and asked for) when the tests have to be built.
            let result = try await XcodeProjectManager().testList(project: url, scheme: scheme, refresh: self.refresh, keepFailure: self.keepFailure, device: {
                let device = try await Choosing.device(udid: self.device, output: output)

                if output.json {
                    output.emit(event: JSONEvent(event: "building"))
                } else {
                    output.say(text: "Building \(scheme) for \(device.name)…")
                }

                return device
            }, watch: { urls in
                if output.json {
                    output.emit(event: JSONEvent(event: "watch", watch: urls.map { url in
                        return url.path
                    }))
                }
            }, step: { step in
                if output.json {
                    output.emit(event: JSONEvent(event: "step", line: step))
                }
            })

            if output.json {
                output.emit(event: JSONEvent(event: "tests", tests: result.tests))
            } else {
                for test in result.tests {
                    output.say(text: test)
                }

                if result.wasSaved {
                    output.say(text: "(Nothing that decides \(scheme)'s tests has changed since they were last listed, so nothing was built. --refresh builds anyway.)")
                }
            }
        }
    }
}
