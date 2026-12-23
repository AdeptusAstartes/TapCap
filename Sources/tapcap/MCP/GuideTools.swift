//
//  GuideTools.swift
//  TapCap
//
//  Created on 12/23/26.
//

import MCP

/// The tool that tells an AI agent how to make a video from nothing.
enum GuideTools {
    static func add(to server: Server) async {
        await server.addTool(Tool(
            name: "preview_guide",
            description: """
            How to make an App Store preview or another video of someone's app when there's no flow or test for it yet: what to ask \
            them, how to write one that's good to watch, and what to check. Read it before you start.
            """,
            title: "Read the preview guide",
            annotations: [.readOnly]
        )) { arguments, context in
            return .text(PreviewGuide.text)
        }
    }
}
