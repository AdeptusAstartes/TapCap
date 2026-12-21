//
//  EditCommand.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import ArgumentParser
import Foundation

struct EditCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "edit",
        abstract: "Open a TapCap file in your editor, creating it if it's missing.",
        discussion: "Uses $VISUAL or $EDITOR, or the default text editor."
    )

    @Argument(help: "A Maestro flow (.yaml) or a project file (.tapcap). Defaults to the last one used.")
    var file: String?

    func run() async throws {
        let output = Output(json: false)

        try await perform(output: output) {
            let file = try Choosing.tapCapFile(argument: self.file, create: true, output: output)
            Choosing.remember(file: file)

            let environment = ProcessInfo.processInfo.environment
            let editor = environment["VISUAL"] ?? environment["EDITOR"]
            let process = Process()

            if let editor, !editor.isEmpty {

                // Through the shell, so an editor with arguments ("code --wait") works.
                process.executableURL = URL(fileURLWithPath: "/bin/sh")
                process.arguments = ["-c", "\(editor) \"$1\"", "sh", file.url.path]
            } else {
                // -t: in the default text editor. TapCap itself is the default app for its files.
                process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
                process.arguments = ["-t", file.url.path]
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
