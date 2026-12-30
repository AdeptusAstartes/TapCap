//
//  GuideCommand.swift
//  TapCap
//
//  Created on 12/23/26.
//

import ArgumentParser

/// What `tapcap guide` can explain.
enum GuideTopic: String, ExpressibleByArgument, CaseIterable {
    case preview
    case fingerScripts = "finger-scripts"

    var text: String {
        switch self {
        case .preview:
            return PreviewGuide.text

        case .fingerScripts:
            return FingerScriptGuide.text
        }
    }
}

struct GuideCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "guide",
        abstract: "Show an AI agent how to make a video of an app, or change the flow or test for one.",
        discussion: "The MCP server gives the same guides, as preview_guide and finger_script_guide."
    )

    @Argument(help: "What to explain: making a video, or moving the finger from a script in a Maestro flow.")
    var topic = GuideTopic.preview

    func run() {
        print(self.topic.text)
    }
}
