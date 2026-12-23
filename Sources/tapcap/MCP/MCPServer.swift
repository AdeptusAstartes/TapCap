//
//  MCPServer.swift
//  TapCap
//
//  Created on 12/22/26.
//

import TapCapCore
import MCP

/// TapCap's tools for AI agents, over the Model Context Protocol. The library answers in whichever version of the
/// protocol the app speaks, the newest (2026-07-28) included. The tools use the same code as the other commands.
enum MCPServer {

    /// What the AI is told about TapCap before it uses any tool.
    static let instructions = """
    TapCap records a Maestro flow, an XCUITest, or an Android UI test on a running iOS Simulator or Android emulator \
    on the person's Mac, and draws every touch on the video. All paths are full paths on that Mac.

    If someone wants an App Store preview or another video, and there's no flow or test that shows what they want, call \
    preview_guide first: it says how to make one with them.

    To record: list_devices, list_tests if you don't know the flow or test, then record_take. A build and a recording can take \
    minutes, so record_take returns early: call check_progress until it's finished. A take is rendered when it's \
    recorded. To change its look after that: change_style, which shows the take in the new style in TapCap's Preview, \
    with no rendering. Call render_take only once they're happy with the look. Check a finished video with get_frames before you say \
    it's done, and give the person its full path.

    Change only what was asked for. Don't change the person's app, flows, or tests to get a better recording without asking. \
    An App Store preview has to be 15 to 30 seconds long; if a take isn't, say so and offer to write a longer flow or test.
    """

    static func make(jobs: JobManager) async -> Server {
        let server = Server(info: Implementation(name: "tapcap", version: TapCapVersion.current, title: "TapCap"),
                            instructions: self.instructions)
        await TestTools.add(to: server, jobs: jobs)
        await TakeTools.add(to: server, jobs: jobs)
        await StyleTools.add(to: server)
        await GuideTools.add(to: server)
        return server
    }

    /// Runs a tool's work and answers with its text, after anything TapCap had to say along the way. An error is
    /// an answer too: the AI reads it and can try again.
    static func answer(work: (Output) async throws -> String) async throws -> CallTool.Result {
        let messages = Messages()
        let output = Output { text in
            messages.add(text: text)
        }

        do {
            let text = try await work(output)
            return .text((messages.all + [text]).joined(separator: "\n"))
        } catch let error as CancellationError {
            throw error
        } catch {
            return .error((messages.all + [String(describing: error)]).joined(separator: "\n"))
        }
    }

    /// A tool's input: an object with these properties.
    static func schema(properties: [String: Value], required: [Value] = []) -> Value {
        return ["type": "object", "properties": .object(properties), "required": .array(required), "additionalProperties": false]
    }

    static func text(description: String) -> Value {
        return ["type": "string", "description": .string(description)]
    }
}
