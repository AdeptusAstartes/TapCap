//
//  Adept.swift
//  Adept
//
//  Created on 12/15/26.
//

import AdeptCore
import ArgumentParser
import Foundation

@main
struct Adept: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "adept",
        abstract: "Touch indicators for iOS Simulator recordings.",
        discussion: """
        Adept records a Maestro flow or a UI test on the iOS Simulator (recording.mov) and draws \
        its touches as a transparent touch overlay (touch-overlay.mov) to put above the recording \
        in a video editor, plus the recording with the touches drawn in (combined.mp4).

        Start with: adept take path/to/flow.yaml
        Or: adept take App.xcodeproj --scheme App --test AppUITests/PreviewTests/testPreview
        """,
        version: AdeptVersion.current,
        subcommands: [TakeCommand.self, TestsCommand.self, OverlayCommand.self, ListCommand.self, DeleteCommand.self, EditCommand.self, ShowCommand.self]
    )
}

/// Options every command has. Only the app uses them.
struct AppOptions: ParsableArguments {

    /// One JSON object per line, for the Mac app.
    @Flag(help: .hidden)
    var json = false
}

/// Runs a command's work, printing any error (as JSON with `--json`) before exiting.
func perform(output: Output, work: () async throws -> Void) async throws {
    do {
        try await work()
    } catch is ReportedError {
        throw ExitCode.failure
    } catch let exit as ExitCode {
        throw exit
    } catch {
        output.endProgress()
        output.fail(text: String(describing: error))
        throw ExitCode.failure
    }
}

/// Makes the GPU renderer.
func makeRenderer() throws -> TouchRenderer {
    return try TouchRenderer()
}
