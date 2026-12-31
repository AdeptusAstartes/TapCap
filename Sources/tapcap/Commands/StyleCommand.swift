//
//  StyleCommand.swift
//  TapCap
//
//  Created on 12/22/26.
//

import TapCapCore
import ArgumentParser
import Foundation

struct StyleCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "style",
        abstract: "Show or change how a project's touches look.",
        discussion: """
        Changes the project file, which every later take uses. To draw a take again in the new style, run \
        `tapcap overlay` afterward. With nothing to change, shows the style as it is.
        """
    )

    @Argument(help: "A Maestro flow (.yaml) or a project file (.tapcap). Defaults to the last one used.")
    var file: String?

    @Option(help: "A preset, like ring.Filled, or one you've saved, like \"saved.My Pop\". --list shows them.")
    var preset: String?

    @Option(help: "The touches' color, like \"#FF8800\".")
    var color: String?

    @Option(help: "The touches' size in video pixels, 30 to 200.")
    var size: Double?

    @Option(help: "The effects to have on, separated by commas, like neon,ripple, or none.")
    var effects: String?

    @Option(help: "The extra videos each take makes, separated by commas (appStorePreview, square, widescreen), or none.")
    var outputs: String?

    @Flag(inversion: .prefixedNo, help: "Record with a clean status bar: 9:41 (12:00 on Android), and full battery and signal. Only changes new takes.")
    var statusBar: Bool?

    @Flag(inversion: .prefixedNo, help: "Put a click on each beat in the combined video, for a Maestro flow that sets BPM. Takes already recorded need rendering again.")
    var clickTrack: Bool?

    @Flag(help: "List the presets and effects.")
    var list = false

    func run() async throws {
        let output = Output(json: false)

        try await perform(output: output) {
            if self.list {
                output.say(text: StyleEditing.choices())
                return
            }

            let editing = StyleEditing(style: StyleChange(preset: self.preset, color: self.color, size: self.size, effects: Self.names(in: self.effects)),
                                       outputs: Self.names(in: self.outputs), statusBar: self.statusBar, clickTrack: self.clickTrack)
            output.say(text: StyleEditing.summary(file: try editing.run(file: self.file, output: output)))
        }
    }

    /// The names in a list like "neon,ripple"; "none" is an empty one.
    private static func names(in list: String?) -> [String]? {
        guard let list else {
            return nil
        }

        return list == "none" ? [] : list.split(separator: ",").map { name in
            return name.trimmingCharacters(in: .whitespaces)
        }
    }
}
