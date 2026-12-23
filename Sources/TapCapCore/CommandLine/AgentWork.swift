//
//  AgentWork.swift
//  TapCap
//
//  Created on 12/23/26.
//

import Foundation

/// A take or render an AI agent is having TapCap do, for the app to show as it happens. The MCP server does the
/// work and writes what happens to a file: this first, then the same `CommandEvent`s `tapcap --json` prints, one to
/// a line. The file is there only while the work is going on.
public struct AgentWork: Codable, Sendable {

    public enum Kind: String, Codable, Sendable {
        case take
        case render
    }

    /// Tells this work from the same server's next.
    public var id = UUID()

    public var kind: Kind

    /// The project file.
    public var file: URL

    /// The device a take is recorded on, by its ID.
    public var device: String?

    /// The folder of the take being rendered.
    public var take: String?

    /// The MCP server doing it.
    public var processID: Int32

    /// Where MCP servers write what they're doing, each to its own file.
    public static var folder: URL {
        return TapCapState.url.deletingLastPathComponent().appending(path: "Agents")
    }

    public var url: URL {
        return Self.folder.appending(path: "\(self.processID).jsonl")
    }

    /// Whether the server is still running. One that was killed leaves its file behind.
    public var isAlive: Bool {
        return kill(self.processID, 0) == 0
    }

    public init(kind: Kind, file: URL, device: String? = nil, take: String? = nil, processID: Int32 = ProcessInfo.processInfo.processIdentifier) {
        self.kind = kind
        self.file = file
        self.device = device
        self.take = take
        self.processID = processID
    }

    /// What an agent is having TapCap do now, or nil.
    public static func current() -> AgentWork? {
        let files = (try? FileManager.default.contentsOfDirectory(at: self.folder, includingPropertiesForKeys: nil)) ?? []

        return files.compactMap { file in
            guard let text = try? String(contentsOf: file, encoding: .utf8), let line = text.split(separator: "\n").first else {
                return nil
            }

            return try? JSONDecoder().decode(AgentWork.self, from: Data(line.utf8))
        }.first { work in
            return work.isAlive
        }
    }

    /// Asks the server to stop its take, as the agent's own `stop_take` would.
    public func stop() {
        kill(self.processID, Self.stopSignal)
    }

    /// The signal that stops a server's take. SIGINT would end the server itself.
    public static let stopSignal = SIGUSR1

    /// The events so far, then each one as it's written, until the work is over.
    public func events() -> AsyncStream<CommandEvent> {
        return AsyncStream { continuation in
            let reading = Task.detached {
                guard let handle = try? FileHandle(forReadingFrom: self.url) else {
                    continuation.finish()
                    return
                }

                var buffer = LineBuffer()

                while !Task.isCancelled {
                    // Checked before reading, so nothing written just before the end is missed.
                    let isOver = !self.isAlive || !FileManager.default.fileExists(atPath: self.url.path)
                    let data = (try? handle.readToEnd()) ?? Data()

                    for line in buffer.lines(adding: data) {
                        if let event = CommandEvent.decode(line: line) {
                            continuation.yield(event)
                        }
                    }

                    if isOver {
                        break
                    }

                    // Short enough that touches are still drawn as they happen.
                    try? await Task.sleep(for: .milliseconds(20))
                }

                continuation.finish()
            }

            continuation.onTermination = { reason in
                reading.cancel()
            }
        }
    }
}

/// Writes what an AI agent is having TapCap do, for the app. Never fails: the work matters more than showing it.
public final class AgentWorkWriter: Sendable {
    private let url: URL
    private let handle: FileHandle?

    public init(work: AgentWork) {
        self.url = work.url
        try? FileManager.default.createDirectory(at: AgentWork.folder, withIntermediateDirectories: true)

        // Written whole, so the app never finds a file with half of its first line.
        if let line = try? JSONEncoder().encode(work) {
            try? (line + Data("\n".utf8)).write(to: work.url, options: .atomic)
        }

        self.handle = try? FileHandle(forWritingTo: work.url)
        _ = try? self.handle?.seekToEnd()
    }

    public func add(event: CommandEvent) {
        if let line = try? event.encoded() {
            try? self.handle?.write(contentsOf: Data((line + "\n").utf8))
        }
    }

    /// The work is over.
    public func end() {
        try? self.handle?.close()
        try? FileManager.default.removeItem(at: self.url)
    }
}
