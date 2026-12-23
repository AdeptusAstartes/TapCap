//
//  TapCap.swift
//  TapCap
//
//  Created on 12/15/26.
//

import TapCapCore
import ArgumentParser
import Foundation

@main
struct TapCap: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "tapcap",
        abstract: "Touch indicators for iOS Simulator and Android emulator recordings.",
        discussion: """
        TapCap records a Maestro flow or a UI test on a simulator or emulator (recording.mov) and \
        draws its touches as a transparent touch overlay (touch-overlay.mov) to put above the recording \
        in a video editor, plus the recording with the touches drawn in (combined.mp4).

        Start with: tapcap take path/to/flow.yaml
        Or: tapcap take App.xcodeproj --scheme App --test AppUITests/PreviewTests/testPreview
        """,
        version: TapCapVersion.current,
        subcommands: [TakeCommand.self, TestsCommand.self, OverlayCommand.self, StyleCommand.self, ListCommand.self, DeleteCommand.self,
                      EditCommand.self, ShowCommand.self, GuideCommand.self, MCPCommand.self, PreviewCommand.self]
    )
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
