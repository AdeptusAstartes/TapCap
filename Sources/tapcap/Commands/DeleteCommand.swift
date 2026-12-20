//
//  DeleteCommand.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import ArgumentParser
import Foundation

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
                return URL(argument: take)
            }

            // Works on a take that can't be read too, so it can always be cleared away.
            var trashed: [TrashedTake] = []

            for folder in folders {
                trashed.append(TrashedTake(folder: folder, trashed: try Take.moveToTrash(folder: folder)))
                output.say(text: "Moved \(folder.lastPathComponent) to the Trash.")
            }

            output.emit(event: .deleted(trashed))
        }
    }
}
