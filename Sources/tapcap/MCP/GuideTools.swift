//
//  GuideTools.swift
//  TapCap
//
//  Created on 12/23/26.
//

import MCP

/// The tools that tell an AI agent how to make a video, and how to write touches Maestro can't make.
enum GuideTools {
    static func add(to server: Server) async {
        await server.addTool(Tool(
            name: "preview_guide",
            description: """
            How to make an App Store preview or another video of someone's app: what to ask them, how to write a flow or test \
            that's good to watch, and what to check. Read it before you write or change a flow or test for a video.
            """,
            title: "Read the preview guide",
            annotations: [.readOnly]
        )) { arguments, context in
            return .text(PreviewGuide.text)
        }

        await server.addTool(Tool(
            name: "finger_script_guide",
            description: """
            How to move the finger from a script in a Maestro flow, on an iOS simulator: fast taps with no waits between them, \
            scrolls that stop in an exact place, quick swipes, and pinches. It has the script to use. Read it before you \
            write one, or if a flow's taps are too slow or its scrolls stop in the wrong place.
            """,
            title: "Read the finger script guide",
            annotations: [.readOnly]
        )) { arguments, context in
            return .text(FingerScriptGuide.text)
        }
    }
}
