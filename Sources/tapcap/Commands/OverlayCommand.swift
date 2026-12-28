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
        discussion: "Rewrites touch-overlay.mov and combined.mp4. With no take, the newest take of the last TapCap file used. Ctrl-C stops it, and the take keeps the videos it had."
    )

    @Argument(help: "A take folder, or a TapCap file or flow (for its newest take).")
    var take: String?

    @Option(help: ArgumentHelp("Also save a copy of the finished video here, to keep it when the take is rendered again. Never replaces a file.", valueName: "file.mp4"))
    var saveCopy: String?

    @Option(help: "With --save-copy, the extra video to copy instead: \(VideoOutput.allCases.map(\.rawValue).joined(separator: ", ")).")
    var output: String?

    @Option(help: ArgumentHelp(FrameRate.help))
    var fps: FrameRate?

    /// The TapCap file to take the style from, which may have moved since the take. The app passes this.
    @Option(help: .hidden)
    var tapCapFile: String?

    @OptionGroup
    var options: AppOptions

    func validate() throws {
        if self.output != nil && self.saveCopy == nil {
            throw ValidationError("--output says which video --save-copy copies, so give --save-copy too.")
        }
    }

    func run() async throws {
        let output = Output(json: self.options.json)

        try await perform(output: output) {
            let (take, file) = try Choosing.take(argument: self.take, output: output)

            // The file named or used last, rather than where the take says its file was: it may have moved since.
            let (settings, warning) = TakeExporter.settings(of: take, tapCapFile: self.tapCapFile.map(URL.init(argument:)) ?? file?.url)

            if let warning {
                output.warn(text: warning)
            }

            let copy = try self.saveCopy.map { path in
                return VideoCopy(destination: URL(argument: path), output: try self.output.map(StyleEditing.videoOutput))
            }
            try copy?.check(settings: settings)

            // Most takes' touches don't come from the driver log, so most takes don't name one.
            if let log = take.record.driverLog, !FileManager.default.fileExists(atPath: log) {
                output.warn(text: "Maestro's driver log for this take is gone (Maestro deletes its output after 14 days), so the touches saved with the take are used.")
            }

            let renderer = try TouchRenderer()
            output.say(text: "Take: \(take.folder.path)")

            let rendering = TakeRender()
            let interrupts = Interrupts {
                rendering.stop()
            }

            defer {
                interrupts.cancel()
            }

            let exported = try await rendering.run(take: take, settings: settings, frameRate: FrameRate.chosen(given: self.fps),
                                                   renderer: renderer) { fraction in
                output.progress(label: "Rendering", fraction: fraction)
            }

            output.endProgress()

            guard let exported else {
                output.say(text: "Stopped. The take is as it was before.")
                return
            }

            for warning in exported.warnings {
                output.warn(text: warning)
            }

            output.say(text: "Wrote the touch overlay and combined video in \(exported.folderNames.joined(separator: ", ")).")

            if let copy {
                try copy.save(take: take)
                output.say(text: "Saved a copy: \(copy.destination.path)")
            }
        }
    }
}
