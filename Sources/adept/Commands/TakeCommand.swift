//
//  TakeCommand.swift
//  Adept
//
//  Created on 12/15/26.
//

import AdeptCore
import ArgumentParser
import Foundation

struct TakeCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "take",
        abstract: "Record a flow or UI test and draw its touches.",
        discussion: """
        Records the booted simulator while Maestro runs the flow (or xcodebuild runs the UI test), \
        then writes recording.mov, touch-overlay.mov and combined.mp4 into a new take folder. UI \
        tests are built before recording starts. Ctrl-C stops the take early and keeps what was recorded.

        Give a flow (.yaml), an Xcode project or workspace with --scheme and --test, or an Adept \
        file (.adept.json). A flow uses the Adept file beside it (flow.adept.json), and a UI test \
        one beside the project, named after the test; either is created with the default settings \
        if it's missing. With none, the last one used runs again.
        """
    )

    @Argument(help: "A Maestro flow (.yaml), an Xcode project or workspace, or an Adept file (.adept.json).")
    var file: String?

    @Option(help: "For an Xcode project: the scheme that builds the UI tests.")
    var scheme: String?

    @Option(help: "For an Xcode project: the UI test to run, like AppUITests/PreviewTests/testPreview (or a class, or a target).")
    var test: String?

    /// The simulator to record, by UDID. The app passes this after asking.
    @Option(help: .hidden)
    var device: String?

    /// Stop what's already running on the simulator (a Maestro driver) without asking. The app
    /// passes this after asking.
    @Flag(help: .hidden)
    var stopRunningDriver = false

    @OptionGroup
    var options: AppOptions

    func run() async throws {
        let output = Output(json: self.options.json)

        try await perform(output: output) {
            let file = try Choosing.adeptFile(argument: self.file, scheme: self.scheme, test: self.test, create: true, output: output)
            try file.runner.checkTarget()
            Choosing.remember(file: file)

            let device = try await Choosing.device(udid: self.device, output: output)
            try await self.stopLeftover(runner: file.runner, device: device, output: output)

            let renderer = try TouchRenderer()
            let session = TakeSession(file: file, device: device)
            let interrupts = Interrupts {
                output.endProgress()
                output.say(text: "Stopping…")
                session.stop()
            }

            let take = try await session.run(renderer: renderer) { event in
                self.report(event: event, file: file, device: device, output: output)
            }

            interrupts.cancel()
            output.endProgress()

            let result = take.record.passed.map { passed in
                return passed ? "It passed" : "It failed"
            } ?? "Stopped"
            output.emit(event: .recorded(folder: take.folder, passed: take.record.passed))
            output.say(text: "\(result). \(take.record.touches.count) touches.")
            output.say(text: "Take: \(take.folder.path)")
        }
    }

    /// Something left running on the simulator (a Maestro driver) makes the take fail, so it's
    /// stopped first, after asking.
    private func stopLeftover(runner: any TestRunner, device: SimulatorDevice, output: Output) async throws {
        guard let problem = await runner.leftoverProblem(device: device) else {
            return
        }

        if !self.stopRunningDriver {
            guard Choosing.canAsk(output: output) else {
                throw CLIError.leftover(problem)
            }

            output.say(text: problem)

            guard Choosing.confirm(question: "Stop it?") else {
                throw ReportedError()
            }
        }

        await runner.stopLeftover(device: device)
    }

    private func report(event: TakeEvent, file: AdeptFile, device: SimulatorDevice, output: Output) {
        switch event {
        case .phase(let phase):
            output.emit(event: .phase(phase))

            if !output.json {
                self.say(phase: phase, file: file, device: device, output: output)
            }

        case .recordingStarted(let time):
            output.emit(event: .recordingStarted(time))

        case .output(let line):
            output.emit(event: .output(line))
            output.say(text: line)

        case .touch(let touch, let id):
            output.emit(event: .touch(touch, id: id))

        case .warning(let text):
            output.warn(text: text)

        case .progress(let fraction):
            output.progress(label: "Rendering", fraction: fraction)
        }
    }

    private func say(phase: TakePhase, file: AdeptFile, device: SimulatorDevice, output: Output) {
        switch phase {
        case .building:
            output.say(text: "Building the tests…")

        case .recording:
            output.say(text: "Recording \(device.name)…")

        case .running:
            output.say(text: "Running \(file.targetName)…")

        case .stopping:
            output.say(text: "Stopping the recording…")

        case .rendering:
            output.progress(label: "Rendering", fraction: 0)

        case .done:
            output.endProgress()
        }
    }
}
