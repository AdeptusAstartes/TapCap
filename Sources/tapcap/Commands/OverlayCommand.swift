//
//  OverlayCommand.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import ArgumentParser
import Foundation

struct OverlayCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "overlay",
        abstract: "Draw a take's touches again, with the TapCap file's current style.",
        discussion: "Rewrites touch-overlay.mov and combined.mp4. With no take, the newest take of the last TapCap file used."
    )

    @Argument(help: "A take folder, or a TapCap file or flow (for its newest take).")
    var take: String?

    /// The TapCap file to take the style from, which may have moved since the take. The app passes this.
    @Option(help: .hidden)
    var tapCapFile: String?

    @OptionGroup
    var options: AppOptions

    func run() async throws {
        let output = Output(json: self.options.json)

        try await perform(output: output) {
            let (take, file) = try self.chooseTake(output: output)

            // The file named or used last, rather than where the take says its file was: it may have moved since.
            let (settings, warning) = TakeExporter.settings(of: take, tapCapFile: self.tapCapFile.map(URL.init(argument:)) ?? file?.url)

            if let warning {
                output.warn(text: warning)
            }

            // Most takes' touches don't come from the driver log, so most takes don't name one.
            if let log = take.record.driverLog, !FileManager.default.fileExists(atPath: log) {
                output.warn(text: "Maestro's driver log for this take is gone (Maestro deletes its output after 14 days), so the touches saved with the take are used.")
            }

            let renderer = try TouchRenderer()
            output.say(text: "Take: \(take.folder.path)")

            let exported = try await TakeExporter.export(take: take, settings: settings, renderer: renderer) { fraction in
                output.progress(label: "Rendering", fraction: fraction)
            }

            output.endProgress()

            for warning in exported.warnings {
                output.warn(text: warning)
            }

            output.emit(event: .rendered)
            output.say(text: "Wrote the touch overlay and combined video in \(exported.folderNames.joined(separator: ", ")).")
        }
    }

    /// The take to draw, and the TapCap file it was found through, or nil for a take named by its folder.
    private func chooseTake(output: Output) throws -> (take: Take, file: TapCapFile?) {
        if let argument = self.take {
            let url = URL(argument: argument)
            var isFolder: ObjCBool = false

            if FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder) && isFolder.boolValue {
                return (try Take.load(folder: url), nil)
            }
        }

        let file = try Choosing.tapCapFile(argument: self.take, create: false, output: output)

        guard let newest = Take.list(in: file.takesFolderURL).first else {
            throw TakeError.noTakes(file.takesFolderURL)
        }

        return (newest, file)
    }
}
