//
//  StyleTools.swift
//  TapCap
//
//  Created on 12/22/26.
//

import TapCapCore
import MCP

/// The tools that change how touches look.
enum StyleTools {
    struct ChangeArguments: Decodable, Sendable {
        var project: String?
        var preset: String?
        var color: String?
        var size: Double?
        var effects: [String]?
        var outputs: [String]?
        var statusBar: Bool?
        var clickTrack: Bool?
    }

    static func add(to server: Server) async {
        await server.addTool(Tool(
            name: "list_styles",
            description: "List the presets for how touches look, including ones the person has saved, and the effects each style offers.",
            title: "List styles",
            annotations: [.readOnly]
        )) { arguments, context in
            return try await MCPServer.answer { output in
                return StyleEditing.choices()
            }
        }

        await server.addTool(Tool(
            name: "change_style",
            description: """
            Change how a project's touches look, which extra videos its takes make, its status bar, and its click track. Changes the project file, which every \
            later take uses. If there's a take, TapCap shows it in the new style right away, in its \
            Preview, without rendering. Don't call render_take until they're happy with the look. What you leave out stays as it is, and with \
            nothing to change, this shows the current style. A built-in preset keeps the color, size, and effects there are.
            """,
            inputSchema: MCPServer.schema(properties: [
                "project": MCPServer.text(description: "The full path of a .tapcap project file or a Maestro flow. Without it, the last project used."),
                "preset": MCPServer.text(description: "A preset from list_styles, like ring.Filled."),
                "color": MCPServer.text(description: "The touches' color, like #FF8800, or #FF880080 for half opaque."),
                "size": ["type": "number", "minimum": .double(StyleChange.sizes.lowerBound), "maximum": .double(StyleChange.sizes.upperBound),
                         "description": "The touches' size, in video pixels."],
                "effects": ["type": "array", "items": ["type": "string", "enum": .array(Effect.allCases.map { effect in
                    return .string(effect.rawValue)
                })], "description": "All the effects to have on. Any others are turned off; an empty list turns off all of them."],
                "outputs": ["type": "array", "items": ["type": "string", "enum": .array(VideoOutput.allCases.map { output in
                    return .string(output.rawValue)
                })], "description": "All the extra videos to make besides the original size. An empty list makes none. appStorePreview is for iPhone and iPad only."],
                "statusBar": ["type": "boolean", "description": "Whether to record with a clean status bar: 9:41 (12:00 on Android), and full battery and signal. Only changes new takes."],
                "clickTrack": ["type": "boolean", "description": "Whether the combined video has a click on each beat, to check the timing by ear. Only for a Maestro flow that sets BPM (see finger_script_guide). Takes already recorded need render_take. The extra videos stay silent."]
            ]),
            title: "Change style",
            annotations: [.nonDestructive, .idempotent]
        ), arguments: ChangeArguments.self) { arguments, context in
            return try await MCPServer.answer { output in
                let change = StyleChange(preset: arguments.preset, color: arguments.color, size: arguments.size, effects: arguments.effects)
                let file = try StyleEditing(style: change, outputs: arguments.outputs, statusBar: arguments.statusBar,
                                            clickTrack: arguments.clickTrack).run(file: arguments.project, output: output)
                let summary = StyleEditing.summary(file: file)

                // With no takes yet, there's nothing to preview the style on.
                if change.isEmpty || Take.scan(folder: file.takesFolderURL).takes.isEmpty {
                    return summary
                }

                let shown = await AgentWindow.preview(file: file)
                    ? "TapCap is showing the take in this style now, in its Preview."
                    : "To see the take in this style, the person opens it in TapCap and chooses Preview."
                return summary + "\n" + shown + " Nothing was rendered: call render_take only once they're happy with the look."
            }
        }
    }
}
