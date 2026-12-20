//
//  ShowCommand.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import ArgumentParser
import Foundation

struct ShowCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "show",
        abstract: "Print the settings in use and the file they come from."
    )

    @Argument(help: "A Maestro flow (.yaml) or a project file (.tapcap). Defaults to the last one used.")
    var file: String?

    func run() async throws {
        let output = Output(json: false)

        try await perform(output: output) {
            let file = try Choosing.tapCapFile(argument: self.file, create: false, output: output)
            output.say(text: "# \(file.url.path)")

            switch file.settings.runner {
            case .maestro:
                output.say(text: "# Flow: \(file.flowURL.path)")

            case .xcuitest:
                output.say(text: "# UI test: \(file.settings.test) (scheme \(file.settings.scheme) in \(file.projectURL.path))")

            case .instrumented:
                output.say(text: "# Android test: \(file.settings.test) (\(file.settings.variant) of \(file.settings.module) in \(file.projectURL.path))")

            case .manual:
                output.say(text: "# Recorded by hand")
            }

            output.say(text: "# Takes: \(file.takesFolderURL.path)")
            output.say(text: String(decoding: try file.encoded(), as: UTF8.self))
        }
    }
}
