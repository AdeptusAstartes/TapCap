//
//  TakeCommand.swift
//  TapCap
//
//  Created on 12/15/26.
//

import TapCapCore
import ArgumentParser
import Foundation

struct TakeCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "take",
        abstract: "Record a flow or test and draw its touches.",
        discussion: """
        Records the running simulator or emulator while Maestro runs the flow (or Xcode or Gradle runs the test), \
        then writes recording.mov, touch-overlay.mov, and combined.mp4 into a new take folder. \
        Tests are built before recording starts. Ctrl-C stops the take early and keeps what was recorded. Once it's \
        rendering, Ctrl-C stops that: the take is kept, and "tapcap overlay" renders it later.

        Give a flow (.yaml), an Xcode project or workspace with --scheme and --test, an Android \
        project's folder with --module, --variant, and --test, or a project file (.tapcap), which \
        runs the test picked last. A project has one TapCap file, shared with the app. If it has none \
        yet, one is made beside the flow or Xcode project, or in the Android project's folder, or where \
        --settings says. With nothing given, the last one used runs again.
        """
    )

    @Argument(help: "A Maestro flow (.yaml), an Xcode project or workspace, an Android project's folder, or a project file (.tapcap).")
    var file: String?

    @Option(help: "For an Xcode project: the scheme that builds the UI tests.")
    var scheme: String?

    @Option(help: "For an Android project: the Gradle module with the test, like :app.")
    var module: String?

    @Option(help: "For an Android project: the build variant to test, like debug.")
    var variant: String?

    @Option(help: "For a project: the test to run, like AppUITests/PreviewTests/testPreview (or a class, or a target), or com.example.app.JourneyTest#journey (or a class).")
    var test: String?

    @Option(help: "The TapCap file to use, made there if it's missing.")
    var settings: String?

    @Option(help: "The device to record, if more than one is running: a simulator's UDID or an emulator's serial number.")
    var device: String?

    @Option(help: ArgumentHelp(FrameRate.help))
    var fps: FrameRate?

    /// Stop what's already running on the simulator (a Maestro driver) without asking. The app
    /// passes this after asking.
    @Flag(help: .hidden)
    var stopRunningDriver = false

    /// Only run it, reporting its touches, with nothing recorded. For the app's Preview Take, which draws them.
    @Flag(help: .hidden)
    var preview = false

    @OptionGroup
    var options: AppOptions

    func run() async throws {
        let output = Output(json: self.options.json)

        try await perform(output: output) {
            let options = Choosing.TestOptions(scheme: self.scheme, module: self.module, variant: self.variant, test: self.test, settings: self.settings)
            let file = try Choosing.tapCapFile(argument: self.file, options: options, create: true, output: output)
            try file.runner.checkTarget()
            Choosing.remember(file: file)

            let device = try await Choosing.device(id: self.device, platforms: file.settings.runner.platforms, output: output)
            try await self.stopLeftover(runner: file.runner, device: device, output: output)

            let session = TakeSession(file: file, device: device, frameRate: FrameRate.chosen(given: self.fps))
            let interrupts = Interrupts {
                output.endProgress()
                output.say(text: "Stopping…")
                session.interrupt()
            }

            if self.preview {

                // From the app's Pause and Resume.
                let pauses = Interrupts(signal: SIGUSR1) {
                    session.pause()
                }

                let resumes = Interrupts(signal: SIGUSR2) {
                    session.resume()
                }

                let passed = try await session.preview { event in
                    self.report(event: event, file: file, device: device, output: output)
                }

                pauses.cancel()
                resumes.cancel()
                interrupts.cancel()
                output.emit(event: .previewed(passed: passed))
                return
            }

            let take = try await session.run(renderer: try TouchRenderer()) { event in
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

            if !take.isExported {
                output.say(text: "It isn't rendered. To render it: tapcap overlay \"\(take.folder.path)\"")
            }
        }
    }

    /// Something left running on the simulator (a Maestro driver) makes the take fail, so it's
    /// stopped first, after asking.
    private func stopLeftover(runner: any TestRunner, device: any Device, output: Output) async throws {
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

    private func report(event: TakeEvent, file: TapCapFile, device: any Device, output: Output) {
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

    private func say(phase: TakePhase, file: TapCapFile, device: any Device, output: Output) {
        switch phase {
        case .building:
            output.say(text: "Building the tests…")

        case .preparing:
            output.say(text: "Starting Maestro's touch server…")

        case .starting:
            output.say(text: "Starting \(file.targetName)…")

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
