//
//  EmulatorScreenStream.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

public enum EmulatorScreenError: Error, CustomStringConvertible {

    /// The emulator isn't running the server that streams its screen. Every emulator does, except one
    /// started with `-port` and without `-grpc` (tested with emulator 37.2.13).
    case noServer(name: String)
    case noImages(String)

    public var description: String {
        switch self {
        case .noServer(let name):
            return "\(name) is running without its gRPC server, which TapCap shows and records the screen through. Starting an emulator with -port turns that off: start it without -port, or add -grpc 8554."

        case .noImages(let output):
            return "The emulator didn't send its screen. \(output)"
        }
    }
}

/// An emulator's screen at full size, an image each time it changes, from the emulator's gRPC server
/// (`EmulatorController.streamScreenshot` in the SDK's `emulator_controller.proto`).
///
/// gRPC is HTTP/2 with a five-byte header before each message. URLSession can't speak unencrypted
/// HTTP/2, so curl does.
final class EmulatorScreenStream: @unchecked Sendable {

    /// Where the emulator's gRPC server is, and the token it asks for.
    private struct Server {
        var port: String
        var token: String
    }

    private let process = Process()
    private let output = Pipe()
    private let errors = Pipe()
    private let queue = DispatchQueue(label: "TapCap.EmulatorScreenStream", qos: .userInitiated)

    /// - Parameter serial: the emulator's adb serial number.
    init(serial: String) async throws {
        let server = try await Self.server(serial: serial)

        // An ImageFormat asking for format 2 (RGB888), and nothing else: full size, main screen.
        let request = Data([0x08, 0x02])
        let body = Pipe()
        body.fileHandleForWriting.write(Self.header(count: request.count) + request)
        try body.fileHandleForWriting.close()

        self.process.executableURL = URL(fileURLWithPath: "/usr/bin/curl")
        self.process.arguments = [
            "--silent", "--show-error", "--no-buffer", "--http2-prior-knowledge",
            "--header", "content-type: application/grpc", "--header", "te: trailers",

            // From the environment, because other users can see arguments.
            "--variable", "%TAPCAP_TOKEN", "--expand-header", "authorization: Bearer {{TAPCAP_TOKEN}}",
            "--data-binary", "@-",
            "http://localhost:\(server.port)/android.emulation.control.EmulatorController/streamScreenshot"
        ]
        self.process.environment = ["TAPCAP_TOKEN": server.token]
        self.process.standardInput = body
        self.process.standardOutput = self.output
        self.process.standardError = self.errors
    }

    /// Starts the stream. Each image goes to `image` on a background queue, which waits for it: if it's
    /// slow the emulator skips images, so none pile up in memory. `ended` is called on the same queue,
    /// after the last image, with what went wrong if curl said.
    func start(image: @escaping @Sendable (EmulatorImage) -> Void, ended: @escaping @Sendable (String) -> Void) throws {
        try self.process.run()

        self.queue.async {
            while let message = self.nextMessage() {
                if let next = EmulatorImage(message: message) {
                    image(next)
                }
            }

            let problem = String(decoding: self.errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            ended(problem.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    /// Ends the stream. Safe to call more than once.
    func stop() {
        if self.process.isRunning {
            self.process.terminate()
        }
    }

    // MARK: - gRPC
    /// One message, or nil at the end of the stream.
    private func nextMessage() -> Data? {
        guard let header = self.read(count: 5) else {
            return nil
        }

        let count = header.dropFirst().reduce(0) { result, byte in
            return result << 8 | Int(byte)
        }

        return self.read(count: count)
    }

    private func read(count: Int) -> Data? {
        var data = Data(count: count)
        let descriptor = self.output.fileHandleForReading.fileDescriptor

        let complete = data.withUnsafeMutableBytes { buffer in
            var filled = 0

            while filled < count {
                let read = Darwin.read(descriptor, buffer.baseAddress! + filled, count - filled)

                guard read > 0 else {
                    return false
                }

                filled += read
            }

            return true
        }

        return complete ? data : nil
    }

    /// A message's header: a byte for "not compressed", then its length.
    private static func header(count: Int) -> Data {
        return Data([0]) + withUnsafeBytes(of: UInt32(count).bigEndian) { bytes in
            return Data(bytes)
        }
    }

    /// Reads the file the emulator writes about its server. There's none if it has no server.
    private static func server(serial: String) async throws -> Server {
        let path = try await AndroidSDK.console(serial: serial, command: ["avd", "discoverypath"])
        let text = (try? String(contentsOfFile: path, encoding: .utf8)) ?? ""
        var values: [Substring: Substring] = [:]

        for line in text.split(whereSeparator: \.isNewline) {
            if let equals = line.firstIndex(of: "=") {
                values[line[..<equals]] = line[line.index(after: equals)...]
            }
        }

        guard let port = values["grpc.port"], let token = values["grpc.token"] else {
            throw EmulatorScreenError.noServer(name: try await AndroidSDK.console(serial: serial, command: ["avd", "name"]))
        }

        return Server(port: String(port), token: String(token))
    }
}
