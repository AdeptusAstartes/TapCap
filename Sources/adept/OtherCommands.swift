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
        abstract: "Move a take to the Trash.",
        discussion: "The whole take folder goes to the Trash, so it can be put back from the Finder."
    )

    @Argument(help: "A take folder.")
    var take: String

    @OptionGroup
    var options: AppOptions

    func run() async throws {
        let output = Output(json: self.options.json)

        try await perform(output: output) {
            let folder = URL(fileURLWithPath: NSString(string: self.take).expandingTildeInPath).standardizedFileURL
            // Works on a take that can't be read too, so it can always be cleared away.
            try Take.moveToTrash(folder: folder)

            if output.json {
                output.emit(event: JSONEvent(event: "result", take: folder.path))
            } else {
                output.say(text: "Moved \(folder.lastPathComponent) to the Trash.")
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
            output.say(text: "# Flow: \(file.flowURL.path)")
            output.say(text: "# Takes: \(file.takesFolderURL.path)")
            output.say(text: String(decoding: try file.encoded(), as: UTF8.self))
        }
    }
}
