//
//  TakeTools.swift
//  TapCap
//
//  Created on 12/22/26.
//

import TapCapCore
import Foundation
import MCP

/// The tools that record takes, follow them, draw them again, and look at them.
enum TakeTools {
    struct RecordArguments: Decodable, Sendable {
        var target: String?
        var scheme: String?
        var module: String?
        var variant: String?
        var test: String?
        var projectFile: String?
        var device: String?
        var frameRate: FrameRate?
        var stopRunningDriver: Bool?
    }

    struct RenderArguments: Decodable, Sendable {
        var take: String?
        var frameRate: FrameRate?
        var saveCopyTo: String?
        var output: VideoOutput?
    }

    struct ListArguments: Decodable, Sendable {
        var project: String?
    }

    struct DeleteArguments: Decodable, Sendable {
        var takes: [String]
    }

    struct FramesArguments: Decodable, Sendable {
        var take: String?
        var output: VideoOutput?
        var times: [Double]?
    }

    /// The most pictures in one answer: more would be a lot for an AI to read.
    private static let mostFrames = 8

    private static let takeDescription = "The full path of a take's folder, or of a .tapcap project file for the newest take of the flow or test it recorded last. Without it, that of the last project used."

    private static let frameRateSchema: Value = [
        "type": "integer",
        "enum": .array(FrameRate.allCases.map { frameRate in
            return .int(frameRate.rawValue)
        }),
        "description": .string(FrameRate.help)
    ]

    static func add(to server: Server, jobs: JobManager) async {
        await server.addTool(Tool(
            name: "record_take",
            description: """
            Record a flow or test on a running simulator or emulator, with its touches drawn on the video. Xcode and Android tests \
            are built first. Answers when it's finished or after about 40 seconds, whichever is first; then follow it with \
            check_progress. The first take of a project makes its .tapcap project file beside the flow or Xcode project, or \
            in the Android project's folder: tell the person it's there. Don't use the device while it records. Before every \
            call, write the person a sentence in the chat, not only in your reasoning: that you're recording or, if it's \
            another try, what was wrong with the last take and what you changed.
            """,
            inputSchema: MCPServer.schema(properties: [
                "target": MCPServer.text(description: "The full path of a Maestro flow (.yaml), an .xcodeproj or .xcworkspace, an Android project's folder, or a .tapcap project file. Without it, the last flow or test recorded runs again."),
                "scheme": MCPServer.text(description: "For an Xcode project: the scheme."),
                "module": MCPServer.text(description: "For an Android project: the Gradle module, like :app."),
                "variant": MCPServer.text(description: "For an Android project: the build variant, like debug."),
                "test": MCPServer.text(description: "For an Xcode or Android project: the test, as list_tests gives it."),
                "projectFile": MCPServer.text(description: "Where to make or find the project file, ending in .tapcap, instead of beside the flow or test."),
                "device": MCPServer.text(description: "The device's ID from list_devices. Needed if more than one is running."),
                "frameRate": self.frameRateSchema,
                "stopRunningDriver": ["type": "boolean", "description": "Stop what's already running on the device, if this tool said something is. It ends someone's session, so ask the person first."]
            ]),
            title: "Record a take",
            annotations: [.nonDestructive]
        ), arguments: RecordArguments.self) { arguments, context in
            return try await MCPServer.answer { output in
                return try await self.record(arguments: arguments, jobs: jobs, output: output).wait()
            }
        }

        await server.addTool(Tool(
            name: "check_progress",
            description: "Follow the take, render, or test listing that's running. Waits up to about 40 seconds for it to finish, then says how it's going. Once it's finished, gives its result.",
            title: "Check progress",
            annotations: [.readOnly]
        )) { arguments, context in
            return try await MCPServer.answer { output in
                return try await jobs.latest().wait()
            }
        }

        await server.addTool(Tool(
            name: "stop_take",
            description: "Stop the take that's recording. What was recorded so far is kept and its video is made.",
            title: "Stop the take",
            annotations: [.nonDestructive]
        )) { arguments, context in
            return try await MCPServer.answer { output in
                return try await jobs.stop().wait()
            }
        }

        await server.addTool(Tool(
            name: "list_takes",
            description: "List the takes of the flow or test a project recorded last, newest first, with their folders. Each one's takes are in a folder of their own, beside the others'.",
            inputSchema: MCPServer.schema(properties: [
                "project": MCPServer.text(description: "The full path of a .tapcap project file or a Maestro flow. Without it, the last project used.")
            ]),
            title: "List takes",
            annotations: [.readOnly]
        ), arguments: ListArguments.self) { arguments, context in
            return try await MCPServer.answer { output in
                return try self.list(project: arguments.project, output: output)
            }
        }

        await server.addTool(Tool(
            name: "delete_takes",
            description: "Move takes you recorded to the Trash, like earlier tries once the person is happy with one. Ask them first. Takes you didn't record can't be moved.",
            inputSchema: MCPServer.schema(properties: [
                "takes": ["type": "array", "items": ["type": "string"], "minItems": 1, "description": "The full paths of the takes' folders."]
            ], required: ["takes"]),
            title: "Move takes to the Trash"
        ), arguments: DeleteArguments.self) { arguments, context in
            return try await MCPServer.answer { output in
                return try await self.delete(takes: arguments.takes, jobs: jobs)
            }
        }

        await server.addTool(Tool(
            name: "render_take",
            description: "Draw a take's touches again in its project's current style, without recording again. Not for trying out a look: TapCap's Preview shows style changes without rendering, so call this once, when the person is happy with it. Replaces the take's videos, apart from the recording itself: to keep more than one style, save a copy of each.",
            inputSchema: MCPServer.schema(properties: [
                "take": MCPServer.text(description: self.takeDescription),
                "frameRate": self.frameRateSchema,
                "saveCopyTo": MCPServer.text(description: "Also save a copy of the finished video here: a full path ending in .mp4. Never replaces a file."),
                "output": ["type": "string", "enum": .array(VideoOutput.allCases.map { output in
                    return .string(output.rawValue)
                }), "description": "With saveCopyTo, the extra video to copy, instead of the original size."]
            ]),
            title: "Render a take",
            annotations: [.nonDestructive, .idempotent]
        ), arguments: RenderArguments.self) { arguments, context in
            return try await MCPServer.answer { output in
                return try await self.render(arguments: arguments, jobs: jobs, output: output).wait()
            }
        }

        await server.addTool(Tool(
            name: "get_frames",
            description: "See a take's finished video as pictures. Without times, shows its touches, or some of them if there are many: each while the finger is down, and just after it lifts, when some effects happen.",
            inputSchema: MCPServer.schema(properties: [
                "take": MCPServer.text(description: self.takeDescription),
                "output": ["type": "string", "enum": .array(VideoOutput.allCases.map { output in
                    return .string(output.rawValue)
                }), "description": "One of the extra videos, instead of the original size."],
                "times": ["type": "array", "items": ["type": "number"], "maxItems": .int(self.mostFrames), "description": "The moments to show, in seconds."]
            ]),
            title: "See frames",
            annotations: [.readOnly]
        ), arguments: FramesArguments.self) { arguments, context in
            return try await self.frames(arguments: arguments)
        }
    }

    // MARK: - Recording
    /// Checks everything that can be checked first, so a mistake is answered at once, then starts the take.
    private static func record(arguments: RecordArguments, jobs: JobManager, output: Output) async throws -> Job {
        try await jobs.checkFree()
        let options = Choosing.TestOptions(scheme: arguments.scheme, module: arguments.module, variant: arguments.variant,
                                           test: arguments.test, settings: arguments.projectFile)
        let file = try Choosing.tapCapFile(argument: arguments.target, options: options, create: true, output: output)
        try file.runner.checkTarget()
        Choosing.remember(file: file)
        let device = try await Choosing.device(id: arguments.device, platforms: file.settings.runner.platforms, output: output)

        if let problem = await file.runner.leftoverProblem(device: device) {
            guard arguments.stopRunningDriver == true else {
                throw CLIError.leftover(problem)
            }

            await file.runner.stopLeftover(device: device)
        }

        let renderer = try TouchRenderer()
        let frameRate = FrameRate.chosen(given: arguments.frameRate)
        let session = TakeSession(file: file, device: device, frameRate: frameRate)

        return try await jobs.start(title: "recording \(file.targetName) on \(device.name)", stop: {
            session.stop()
        }, interrupt: {
            session.interrupt()
        }, work: { job in
            let take = try await AgentWindow.show(work: AgentWork(kind: .take, file: file.url, device: device.id)) { window in
                let take = try await session.run(renderer: renderer) { event in
                    self.report(event: event, to: job)
                    window?.add(event: CommandEvent(event: event))
                }

                window?.add(event: .recorded(folder: take.folder, passed: take.record.passed))
                await jobs.recorded(take: take.folder)
                return take
            }

            guard take.isExported else {
                return "\(self.result(of: take)). The person stopped the rendering in TapCap, so the take has a recording and no finished video. Render it only if they ask.\n\(self.describe(take: take))"
            }

            return "Finished: \(self.result(of: take)). \(self.rendered(settings: file.settings, frameRate: frameRate))\n\(self.describe(take: take))\n" +
                "Tell the person in the chat how it turned out. If you're going to record again, first say what was wrong and what you'll change."
        })
    }

    private static func report(event: TakeEvent, to job: Job) {
        switch event {
        case .phase(let phase):
            job.report(step: phase.rawValue.capitalized)

        case .output(let line):
            job.report(line: line)

        case .warning(let text):
            job.report(warning: text)

        case .progress(let fraction):
            job.report(progress: fraction)

        case .recordingStarted, .touch:
            break
        }
    }

    private static func render(arguments: RenderArguments, jobs: JobManager, output: Output) async throws -> Job {
        try await jobs.checkFree()
        let (take, file) = try Choosing.take(argument: arguments.take, output: output)
        let (settings, warning) = TakeExporter.settings(of: take, tapCapFile: file?.url)

        if let warning {
            output.warn(text: warning)
        }

        let copy = arguments.saveCopyTo.map { path in
            return VideoCopy(destination: URL(argument: path), output: arguments.output)
        }
        try copy?.check(settings: settings)
        let renderer = try TouchRenderer()
        let rendering = TakeRender()

        return try await jobs.start(title: "rendering \(take.name)", interrupt: {
            rendering.stop()
        }, work: { job in
            job.report(step: "Rendering")
            let frameRate = FrameRate.chosen(given: arguments.frameRate)
            let work = AgentWork(kind: .render, file: URL(filePath: take.record.tapCapFile), take: take.folder.path)
            let exported = try await AgentWindow.show(work: work) { window in
                return try await rendering.run(take: take, settings: settings, frameRate: frameRate, renderer: renderer) { fraction in
                    job.report(progress: fraction)
                    window?.add(event: .progress(fraction))
                }
            }

            guard let exported else {
                return "The person stopped the rendering in TapCap. The take is as it was before. Render it again only if they ask."
            }

            for warning in exported.warnings {
                job.report(warning: warning)
            }

            try copy?.save(take: take)
            let copied = copy.map { copy in
                return "\nCopy: \(copy.destination.path)"
            } ?? ""
            return "\(self.rendered(settings: settings, frameRate: frameRate))\n\(self.describe(take: take))\(copied)"
        })
    }

    // MARK: - Deleting
    /// All of them or none, so a wrong path doesn't leave it half done.
    private static func delete(takes: [String], jobs: JobManager) async throws -> String {
        try await jobs.checkFree()
        let folders = takes.map { take in
            return URL(argument: take)
        }
        try await jobs.checkRecorded(takes: folders)

        for folder in folders {
            _ = try Take.moveToTrash(folder: folder)
        }

        AgentWindow.takesChanged()
        return "Moved to the Trash: " + folders.map(\.lastPathComponent).joined(separator: ", ")
    }

    // MARK: - Describing
    private static func list(project: String?, output: Output) throws -> String {
        let file = try Choosing.tapCapFile(argument: project, create: false, output: output)
        let (takes, unreadable) = Take.scan(folder: file.takesFolderURL)
        let lines = takes.map { take in
            return "\(take.folder.path)\n  \(take.record.device.name), \(self.result(of: take)), \(take.record.touches.count) touches"
        } + unreadable.map { take in
            return "\(take.folder.path)\n  can't be read: \(take.reason)"
        }

        return lines.isEmpty ? "No takes yet in \(file.takesFolderURL.path)." : lines.joined(separator: "\n")
    }

    private static func result(of take: Take) -> String {
        return take.record.passed.map { passed in
            return passed ? "the automation passed" : "the automation failed"
        } ?? "stopped early"
    }

    /// How a take's videos look, so nobody has to ask for the style separately.
    private static func rendered(settings: TapCapSettings, frameRate: Int) -> String {
        return "Rendered at \(frameRate) frames a second with \(settings.style.summary(customPresets: PresetManager().presets()))."
    }

    /// A take, and every finished video it has.
    private static func describe(take: Take) -> String {
        let outputs: [VideoOutput?] = [nil] + VideoOutput.allCases
        let videos = outputs.filter { output in
            return take.has(video: .combined, output: output)
        }.map { output in
            return "\(output?.title ?? "Original size"): \(take.url(of: .combined, output: output).path)"
        }
        let duration = take.record.duration.map { duration in
            return String(format: ", %.1f seconds long", duration)
        } ?? ""

        return """
        Take: \(take.folder.path)
        \(take.record.touches.count) touches\(duration).
        Project file: \(take.record.tapCapFile)
        Videos with the touches drawn in:
        \(videos.joined(separator: "\n"))
        Beside each are recording.mov, without touches, and touch-overlay.mov, the touches alone on a transparent background.
        """
    }

    // MARK: - Frames
    private static func frames(arguments: FramesArguments) async throws -> CallTool.Result {
        var stills: [VideoStills.Still] = []

        var answer = try await MCPServer.answer { output in
            let (take, _) = try Choosing.take(argument: arguments.take, output: output)

            guard take.has(video: .combined, output: arguments.output) else {
                throw CLIError.noVideo(take.url(of: .combined, output: arguments.output))
            }

            let video = take.url(of: .combined, output: arguments.output)
            let duration = try await VideoInfo.load(url: video).duration
            let composer = TouchComposer(style: take.record.exportedSettings?.style ?? TouchStyle())
            let times = arguments.times ?? self.times(of: take.record.touches, duration: duration, composer: composer)
            stills = try await VideoStills.make(video: video, times: Array(times.prefix(self.mostFrames)))

            let touches = take.record.touches.map { touch in
                return String(format: "%.2f to %.2f", touch.start, touch.start + composer.liftTime(of: touch))
            }.joined(separator: ", ")
            let shown = stills.map { still in
                return String(format: "%.2f", still.time)
            }.joined(separator: ", ")
            return """
            \(video.path)
            \(String(format: "%.1f", duration)) seconds long. Touches, from when the finger lands to when it lifts: \(touches.isEmpty ? "none" : touches).
            Pictures, in order, at: \(shown).
            """
        }

        answer.content += stills.map { still in
            return .image(still.jpeg, mimeType: "image/jpeg")
        }
        return answer
    }

    /// Moments that show the touches: a little after each starts, so it's fully drawn, and a little after it lifts,
    /// when a swipe's Ripple happens, say. Without any touches, moments spread over the video.
    private static func times(of touches: [Touch], duration: Double, composer: TouchComposer) -> [Double] {
        if touches.isEmpty {
            let count = 6

            return (0..<count).map { index in
                return duration * (Double(index) + 0.5) / Double(count)
            }
        }

        let step = max(Double(touches.count) / Double(self.mostFrames / 2), 1)

        return stride(from: 0.0, to: Double(touches.count), by: step).flatMap { index in
            let touch = touches[Int(index)]
            return [touch.start + 0.12, touch.start + composer.liftTime(of: touch) + 0.2]
        }
    }
}
