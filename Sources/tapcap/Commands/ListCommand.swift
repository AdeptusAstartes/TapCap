//
//  ListCommand.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import ArgumentParser
import Foundation

struct ListCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "list",
        abstract: "List a TapCap file's takes, newest first."
    )

    @Argument(help: "A Maestro flow (.yaml) or a project file (.tapcap). Defaults to the last one used.")
    var file: String?

    @OptionGroup
    var options: AppOptions

    func run() async throws {
        let output = Output(json: self.options.json)

        try await perform(output: output) {
            let file = try Choosing.tapCapFile(argument: self.file, create: false, output: output)
            let (takes, unreadable) = Take.scan(folder: file.takesFolderURL)

            if output.json {
                let summaries = takes.map { take in
                    return TakeSummary(take: take)
                }

                output.emit(event: .takes(summaries, unreadable: unreadable))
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
