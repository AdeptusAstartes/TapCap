//
//  MCPCommand.swift
//  TapCap
//
//  Created on 12/22/26.
//

import TapCapCore
import ArgumentParser
import Foundation
import MCP

struct MCPCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "mcp",
        abstract: "Let an AI agent use TapCap, through the Model Context Protocol.",
        discussion: """
        The AI agent starts this itself and talks to it over standard input and output. Add it to the agent's MCP \
        servers, with the full path of tapcap as the command and mcp as its only argument.
        """
    )

    func run() async throws {
        let jobs = JobManager()
        let server = await MCPServer.make(jobs: jobs)

        // The app quitting closes standard input, or ends this process with a signal. Either way, a take that's
        // running is stopped cleanly first, so its recording is kept and the simulator isn't left recording.
        let interrupts = [SIGINT, SIGTERM].map { number in
            return Interrupts(signal: number) {
                Task {
                    await server.stop()
                }
            }
        }

        // Stop in the app, while it's showing an agent's take or render.
        let stops = Interrupts(signal: AgentWork.stopSignal) {
            Task {
                await jobs.interrupt()
            }
        }

        try await server.start(transport: StdioTransport())
        try? await server.waitUntilFinished()
        await jobs.finish()
        stops.cancel()

        for interrupt in interrupts {
            interrupt.cancel()
        }
    }
}
