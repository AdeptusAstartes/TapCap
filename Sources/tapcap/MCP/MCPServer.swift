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

    /// What the AI is told about TapCap before it uses any tool. Not every agent's app passes this on: Claude Desktop's
    /// chats seem to get only the tools. So whatever an agent has to do is also in the tools' descriptions, their answers,
    /// or the preview guide.
    static let instructions = """
    TapCap records a Maestro flow, an XCUITest, or an Android UI test on a running iOS Simulator or Android emulator \
    on the person's Mac, and draws every touch on the video. All paths are full paths on that Mac.

    Before you write or change a flow or test for a video, such as an App Store preview, call preview_guide: it says how to \
    do it with the person. To record a flow or test as it is, you don't need it.

    To record: list_devices, list_tests if you don't know the flow or test, then record_take. A build and a recording can take \
    minutes, so record_take returns early: call check_progress until it's finished. A take is rendered when it's \
    recorded. To change its look after that: change_style, which shows the take in the new style in TapCap's Preview, \
    with no rendering. Call render_take only once they're happy with the look. Check a finished video with get_frames before you say \
    it's done, and give the person a link to it.

    Keep the person up to date in the chat, not only in your reasoning, which they may never see. Before you do any of \
    these, say so in a sentence: write or change a Maestro flow or a test, record a take, record again and what was wrong \
    with the last one, or change the style. Say how each take turned out, too. Leave out routine steps, like checking progress.

    When you mention a file, make it a link, with just the file's name as the text.

    Before you first see or tap the app on a simulator or emulator, ask the person which tool to use. If you have a tool \
    that asks questions with choices to pick from, use it. Offer only the tools you have that work on that device, such as \
    Xcode's MCP server for iOS or adb for Android, and always put computer use last. Ask once, then keep to their choice.

    If you can't open that tool's screenshots, ask for access to the folder they're in, even if the person gave it in another \
    chat: each chat needs its own. If you still can't, ask the person whether to use the next tool, computer use included. \
    Work from the code alone only if there's no way to see the app, or they say to.

    Never change the person's app without asking them first: not its code, its resources, or its project settings. That \
    includes small things, like adding an ID so a test can find a button. Maestro flows and UI tests are different: you can \
    write and change those for the recording.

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
