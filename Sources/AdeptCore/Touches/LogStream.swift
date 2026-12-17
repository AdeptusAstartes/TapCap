//
//  LogStream.swift
//  Adept
//
//  Created on 12/16/26.
//

import Foundation

public enum LogStreamError: Error, CustomStringConvertible {
    case didNotStart(String)

    public var description: String {
        switch self {
        case .didNotStart(let output):
            return "The simulator's log stream didn't start: \(output)"
        }
    }
}

/// A simulator's log, streamed (`log stream --style ndjson` inside the simulator) and turned
/// into items as lines arrive. Debug-level lines aren't kept by the simulator, so sources that
/// need them stream from just before recording starts.
final class LogStream<Item: Sendable>: @unchecked Sendable {

    /// A new stream takes about 0.3 s to start receiving, after it says it's filtering.
    static var startDelay: Double {
        return 0.5
    }

    /// Lines can arrive a little after the event; the stream runs this much longer after the test.
    static var endDelay: Double {
        return 0.3
    }

    private let process: StreamingProcess
    private let parse: @Sendable (String) -> Item?
    private let lock = NSLock()
    private var items: [Item] = []
    private var output: [String] = []
    private var streaming = false

    /// - Parameters:
    ///   - predicate: which log lines to stream.
    ///   - parse: the item in one line of ndjson, or nil.
    init(udid: String, predicate: String, parse: @escaping @Sendable (String) -> Item?) {
        self.process = StreamingProcess(executable: "/usr/bin/xcrun", arguments: [
            "simctl", "spawn", udid, "log", "stream", "--level", "debug", "--style", "ndjson", "--predicate", predicate
        ])
        self.parse = parse
    }

    /// Starts the stream and returns once it's receiving.
    func start() async throws {
        try self.process.start { [weak self] line in
            self?.received(line: line)
        }

        // `log stream` first prints "Filtering the log data using …".
        for _ in 0..<200 {
            if self.isStreaming() {
                try await Task.sleep(for: .seconds(Self.startDelay))
                return
            }

            if !self.process.isRunning {
                break
            }

            try await Task.sleep(for: .milliseconds(25))
        }

        self.process.interrupt()
        throw LogStreamError.didNotStart(self.receivedOutput())
    }

    /// Waits for late lines, then stops the stream.
    func finish() async {
        try? await Task.sleep(for: .seconds(Self.endDelay))
        self.stop()
        _ = await self.process.wait()
    }

    func stop() {
        self.process.interrupt()
    }

    /// The items after the first `count`.
    func items(after count: Int) -> [Item] {
        self.lock.lock()

        defer {
            self.lock.unlock()
        }

        return Array(self.items.dropFirst(count))
    }

    private func received(line: String) {
        let item = self.parse(line)
        self.lock.lock()

        defer {
            self.lock.unlock()
        }

        if let item {
            self.items.append(item)
        } else if line.hasPrefix("Filtering the log data") {
            self.streaming = true
        } else if !line.hasPrefix("{") && self.output.count < 20 {
            self.output.append(line)
        }
    }

    private func isStreaming() -> Bool {
        self.lock.lock()

        defer {
            self.lock.unlock()
        }

        return self.streaming
    }

    private func receivedOutput() -> String {
        self.lock.lock()

        defer {
            self.lock.unlock()
        }

        return self.output.joined(separator: "\n")
    }
}
