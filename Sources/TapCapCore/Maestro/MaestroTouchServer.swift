//
//  MaestroTouchServer.swift
//  TapCap
//
//  Created on 12/29/26.
//

import Foundation

public enum MaestroTouchError: Error, CustomStringConvertible {
    case iOSOnly
    case didNotStart(String)

    public var description: String {
        switch self {
        case .iOSOnly:
            return "This flow moves the finger itself, with \(MaestroTouchServer.variable), and that only works on iOS simulators."

        case .didNotStart(let reason):
            return "This flow moves the finger itself, with \(MaestroTouchServer.variable), and the part of Maestro that does it didn't start. It needs Maestro 2.6.0 or later. \(reason)"
        }
    }
}

/// Lets a flow's scripts move the finger themselves, one position at a time. Maestro's own swipes are one straight move,
/// and the screen coasts after them; a script can slow down, or go back a little, so it stops exactly where it should.
///
/// It's the web server `maestro mcp` has for its viewer. A script posts lines such as `touch Down 0.5,0.8` (fractions of
/// the screen, and a second point for a second finger) to `/api/device/input`, on the port in `TAPCAP_TOUCH_PORT`. The flow makes every touch: TapCap only
/// starts the server, for the flows that use it, and stops it afterward.
///
/// Maestro doesn't document these requests, so everything that depends on them is here.
final class MaestroTouchServer: Sendable {

    /// What the flow's scripts read the port from.
    static let variable = "TAPCAP_TOUCH_PORT"

    /// How long the simulator takes to be ready for touches after the first line it's sent: up to 0.6 s measured.
    private static let wakeDelay = 1.5

    let port: Int
    private let process: StreamingProcess

    /// Maestro stops when this closes, so it never outlives TapCap, however TapCap ends.
    private let input = Pipe()
    private let output = OutputTail()

    private init(port: Int) throws {
        self.port = port
        self.process = StreamingProcess(executable: try Maestro.executable(), arguments: ["mcp", "--viewer-port=\(port)"])
        self.process.process.standardInput = self.input
    }

    deinit {
        self.stop()
    }

    /// Starts one for a simulator, and returns it once it can be sent touches.
    static func start(udid: String) async throws -> MaestroTouchServer {
        guard let port = FreePort.find() else {
            throw MaestroTouchError.didNotStart("No port is free on this Mac.")
        }

        let server = try MaestroTouchServer(port: port)

        do {
            try await server.start(udid: udid)
        } catch {
            server.stop()
            throw error
        }

        return server
    }

    func stop() {
        try? self.input.fileHandleForWriting.close()
    }

    private func start(udid: String) async throws {
        let output = self.output

        try self.process.start { line in
            output.add(line: line)
        }

        try await self.waitUntilUp()
        let device = try JSONSerialization.data(withJSONObject: ["platform": "ios", "deviceType": "ios", "deviceId": udid])
        let answer = try await self.post(path: "/api/device/start", body: device)

        guard answer.contains("\"streaming\"") else {
            throw MaestroTouchError.didNotStart("Maestro said: \(answer)")
        }

        // The first line sent is lost, or arrives late. A finger lifting that was never down is no touch at all, so
        // nothing on the screen gets it and it's never in a take.
        _ = try await self.post(path: "/api/device/input", body: Data("touch Up 0,0".utf8))
        try await Task.sleep(for: .seconds(Self.wakeDelay))
    }

    /// Waits for the server to answer, which takes 1 to 3 seconds.
    private func waitUntilUp() async throws {
        let deadline = Date().addingTimeInterval(20)

        while Date() < deadline && self.process.isRunning {
            if (try? await self.send(request: self.request(path: "/"))) != nil {
                return
            }

            try await Task.sleep(for: .milliseconds(100))
        }

        throw MaestroTouchError.didNotStart("Maestro said: \(self.output.text())")
    }

    private func post(path: String, body: Data) async throws -> String {
        var request = self.request(path: path)
        request.httpMethod = "POST"
        request.httpBody = body
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        do {
            return try await self.send(request: request)
        } catch {
            throw MaestroTouchError.didNotStart(error.localizedDescription)
        }
    }

    private func request(path: String) -> URLRequest {
        return URLRequest(url: URL(string: "http://127.0.0.1:\(self.port)\(path)")!, timeoutInterval: 30)
    }

    private func send(request: URLRequest) async throws -> String {
        let (data, response) = try await URLSession.shared.data(for: request)

        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw MaestroTouchError.didNotStart("Maestro said: \(String(decoding: data, as: UTF8.self))")
        }

        return String(decoding: data, as: UTF8.self)
    }

    // MARK: - Finding out whether a flow uses it

    /// Whether a flow, or any flow or script it runs, mentions the variable.
    static func isUsed(by flow: URL) -> Bool {
        var waiting = [flow]
        var seen: Set<String> = []

        while let file = waiting.popLast() {
            guard seen.insert(file.standardizedFileURL.path).inserted, let text = try? String(contentsOf: file, encoding: .utf8) else {
                continue
            }

            if text.contains(Self.variable) {
                return true
            }

            if TapCapFile.isFlow(url: file) {
                waiting += Self.files(in: text, folder: file.deletingLastPathComponent())
            }
        }

        return false
    }

    /// The files a flow runs: `runFlow: login.yaml`, `runScript: drag.js`, or either's `file:`. They're relative to the
    /// flow that names them.
    private static func files(in flow: String, folder: URL) -> [URL] {
        return flow.matches(of: /(?:runFlow|runScript|file)["']?\s*:[ \t]*["']?([^"'#,{}\n]+\.(?:ya?ml|js))\b/).map { match in
            return URL(fileURLWithPath: String(match.1), relativeTo: folder)
        }
    }
}
