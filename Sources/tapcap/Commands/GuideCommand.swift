//
//  GuideCommand.swift
//  TapCap
//
//  Created on 12/23/26.
//

import ArgumentParser

struct GuideCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "guide",
        abstract: "Show an AI agent how to make a video of an app that has no flow or test for it.",
        discussion: "The MCP server gives the same guide, as preview_guide."
    )

    func run() {
        print(PreviewGuide.text)
    }
}
