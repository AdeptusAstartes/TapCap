//
//  CLITests.swift
//  TapCap
//
//  Created on 12/20/26.
//

import AVFoundation
import Foundation
import Testing
@testable import TapCapCore

/// Runs the built TapCap CLI (`tapcap`) as a person would, and checks what it prints, what it exits with, and the files
/// it leaves. Each test gets a home folder of its own (`CFFIXED_USER_HOME`), with copies of the test beds in
/// it, so nothing it does touches anyone's projects, takes, or what TapCap remembers. Only Xcode is needed:
/// the one test that needs Android's tools skips itself without them.
final class CLITests {

    /// What a run printed and how it ended.
    struct Run {
        var status: Int32
        var output: String
        var errors: String
    }

    /// The commands `tapcap --help` lists. `preview` is hidden: it only makes the docs' clips.
    static let commands = ["take", "tests", "overlay", "style", "list", "delete", "edit", "show", "guide", "mcp"]

    let home: URL
    let repository: URL

    init() throws {
        self.home = FileManager.default.temporaryDirectory.appendingPathComponent("tapcap-cli-tests-\(UUID().uuidString)")
        self.repository = self.home.appendingPathComponent("Repository")
        try FileManager.default.createDirectory(at: self.repository, withIntermediateDirectories: true)

        // The repository's test beds, without what their builds leave.
        let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let copy = Process()
        copy.executableURL = URL(fileURLWithPath: "/usr/bin/rsync")
        // Without local.properties too, which only exists on machines that have opened it in Android Studio.
        copy.arguments = ["-a", "--exclude", "build", "--exclude", ".gradle", "--exclude", ".kotlin", "--exclude", "local.properties",
                          source.appendingPathComponent("TestBed").path, self.repository.path]
        try copy.run()
        copy.waitUntilExit()
    }

    // Everything a test made, including the Gradle its own home folder downloads (about 800 MB).
    deinit {
        try? FileManager.default.removeItem(at: self.home)
    }

    // MARK: - Help and usage

    @Test func helpListsEveryCommand() async throws {
        let help = try await self.tapcap(arguments: ["--help"])
        #expect(help.status == 0)

        for command in Self.commands {
            #expect(help.output.contains("  \(command) "), "\(command) is missing from --help")

            let own = try await self.tapcap(arguments: [command, "--help"])
            #expect(own.status == 0, "\(command) --help failed: \(own.errors)")
        }

        let version = try await self.tapcap(arguments: ["--version"])
        #expect(version.status == 0)
        #expect(version.output.trimmingCharacters(in: .whitespacesAndNewlines) == TapCapVersion.current)
    }

    @Test func badUsageSaysWhatsWrong() async throws {
        let command = try await self.tapcap(arguments: ["record"])
        #expect(command.status == 64)
        #expect(command.errors.contains("record"))

        let option = try await self.tapcap(arguments: ["list", "--colour"])
        #expect(option.status == 64)
        #expect(option.errors.contains("--colour"))
    }

    // MARK: - TapCap files

    // `edit` makes the flow's TapCap file and remembers it, so the bare commands after it work on it.
    @Test func editMakesTheFileTheOtherCommandsUse() async throws {
        let flow = self.repository.appendingPathComponent("TestBed/maestro/like.yaml")
        let edit = try await self.tapcap(arguments: ["edit", flow.path], environment: ["EDITOR": "true"])
        #expect(edit.status == 0, "\(edit.errors)")

        let file = try self.rememberedFile()
        #expect(FileManager.default.fileExists(atPath: file.url.path))
        #expect(file.flowURL.standardizedFileURL == flow.standardizedFileURL)

        let show = try await self.tapcap(arguments: ["show"])
        #expect(show.status == 0, "\(show.errors)")
        #expect(show.output.contains("# \(file.url.path)"))
        #expect(show.output.contains("# Flow: \(flow.path)"))

        let takes = try await self.takesFolder()
        let list = try await self.tapcap(arguments: ["list"])
        #expect(list.status == 0, "\(list.errors)")
        #expect(list.output.contains("No takes yet in \(takes.path)."))
    }

    @Test func nothingToShowIsAnError() async throws {
        let unused = try await self.tapcap(arguments: ["show"])
        #expect(unused.status == 1)
        #expect(unused.errors.contains("No TapCap file has been used yet."))

        let missing = self.repository.appendingPathComponent("Missing.tapcap")
        let named = try await self.tapcap(arguments: ["show", missing.path])
        #expect(named.status == 1)
        #expect(named.errors.hasPrefix("Error: "))
    }

    // MARK: - Takes

    @Test func listShowsTakesNewestFirst() async throws {
        let file = try await self.makeFile()
        let folder = try await self.takesFolder()
        try await self.makeTake(file: file, name: "2026-12-20 09.00.00", touches: 2, passed: true)
        try await self.makeTake(file: file, name: "2026-12-20 10.00.00", touches: 1, passed: false)
        let broken = folder.appendingPathComponent("2026-12-20 08.00.00")
        try FileManager.default.createDirectory(at: broken, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: broken.appendingPathComponent(Take.recordFileName))

        let list = try await self.tapcap(arguments: ["list"])
        #expect(list.status == 0, "\(list.errors)")
        let lines = list.output.split(separator: "\n").map(String.init)
        try #require(lines.count == 4, "list printed \(list.output)")
        #expect(lines[0] == folder.path)
        #expect(lines[1].hasPrefix("  2026-12-20 10.00.00"))
        #expect(lines[1].contains("failed  1 touches"))
        #expect(lines[2].hasPrefix("  2026-12-20 09.00.00"))
        #expect(lines[2].contains("passed  2 touches"))
        #expect(lines[3].hasPrefix("  2026-12-20 08.00.00  can't be read"))

        // What the app reads.
        let json = try await self.tapcap(arguments: ["list", "--json"])
        let events = json.output.split(separator: "\n").compactMap { line in
            return CommandEvent.decode(line: String(line))
        }

        guard case .takes(let takes, let unreadable) = try #require(events.first) else {
            Issue.record("list --json printed \(json.output)")
            return
        }

        #expect(takes.map(\.folderURL.lastPathComponent) == ["2026-12-20 10.00.00", "2026-12-20 09.00.00"])
        #expect(takes.map(\.touches) == [1, 2])
        #expect(takes.map(\.passed) == [false, true])
        #expect(unreadable.map(\.name) == ["2026-12-20 08.00.00"])
    }

    // `overlay` draws a take's touches again: the touch overlay and the combined video, at the recording's size.
    @Test func overlayRendersATake() async throws {
        let file = try await self.makeFile()
        let take = try await self.makeTake(file: file, name: "2026-12-20 09.00.00", touches: 2, passed: true)
        try await self.makeRecording(url: take.recordingURL, width: 320, height: 640)

        let overlay = try await self.tapcap(arguments: ["overlay", take.folder.path])
        #expect(overlay.status == 0, "\(overlay.errors)")

        for url in [take.touchOverlayURL, take.combinedURL] {
            #expect(FileManager.default.fileExists(atPath: url.path), "\(url.lastPathComponent) wasn't written")
            #expect(try await self.size(of: url) == CGSize(width: 320, height: 640))
        }
    }

    // Ctrl-C while a take is rendered again: the videos it had are still there, and nothing half made.
    @Test func overlayStoppedKeepsTheVideos() async throws {
        let file = try await self.makeFile()
        let take = try await self.makeTake(file: file, name: "2026-12-20 09.00.00", touches: 1, passed: true)
        try await self.makeRecording(url: take.recordingURL, width: 320, height: 640)
        let first = try await self.tapcap(arguments: ["overlay", take.folder.path])
        try #require(first.status == 0, "\(first.errors)")
        let before = try [take.touchOverlayURL, take.combinedURL].map { url in
            return try Data(contentsOf: url)
        }

        let stopped = try await self.tapcap(arguments: ["overlay", take.folder.path], interruptAt: "Rendering")
        #expect(stopped.status == 0, "\(stopped.errors)")
        #expect(stopped.output.contains("Stopped."), "It wasn't stopped: \(stopped.output)")
        #expect(try [take.touchOverlayURL, take.combinedURL].map { url in
            return try Data(contentsOf: url)
        } == before)
    }

    // Rendering again replaces a take's videos, so a copy is how to keep one in another style.
    @Test func overlaySavesACopyAndNeverReplacesAFile() async throws {
        let file = try await self.makeFile()
        let take = try await self.makeTake(file: file, name: "2026-12-20 09.00.00", touches: 1, passed: true)
        try await self.makeRecording(url: take.recordingURL, width: 320, height: 640)
        let copy = self.home.appendingPathComponent("Copies/first.mp4")

        let first = try await self.tapcap(arguments: ["overlay", take.folder.path, "--save-copy", copy.path])
        #expect(first.status == 0, "\(first.errors)")
        let saved = try Data(contentsOf: copy)
        #expect(try saved == Data(contentsOf: take.combinedURL))

        let second = try await self.tapcap(arguments: ["overlay", take.folder.path, "--save-copy", copy.path])
        #expect(second.status != 0)
        #expect(try Data(contentsOf: copy) == saved)

        // An extra video the project doesn't make.
        let square = self.home.appendingPathComponent("square.mp4")
        let third = try await self.tapcap(arguments: ["overlay", take.folder.path, "--save-copy", square.path, "--output", "square"])
        #expect(third.status != 0)
        #expect(!FileManager.default.fileExists(atPath: square.path))
    }

    // App Store Connect takes nothing faster than 30, so that one never changes.
    @Test(arguments: [(nil, 60), (false, 30), (true, 60)])
    func everythingButTheAppStorePreviewFollowsTheFrameRate(rendersAt60: Bool?, frameRate: Int) async throws {
        var file = try await self.makeFile()
        file.settings.outputs = [.appStorePreview, .square]
        try file.save()
        let take = try await self.makeTake(file: file, name: "2026-12-20 09.00.00", touches: 1, passed: true)
        try await self.makeRecording(url: take.recordingURL, width: 320, height: 640)
        let url = self.home.appendingPathComponent("Library/Application Support/TapCap/state.json")
        var state = TapCapState.load(from: url)
        state.rendersAt60 = rendersAt60
        state.save(to: url)

        let overlay = try await self.tapcap(arguments: ["overlay", take.folder.path])
        #expect(overlay.status == 0, "\(overlay.errors)")

        for video in [TakeVideo.combined, .touchOverlay] {
            #expect(try await self.frameRate(of: take.url(of: video)) == frameRate)
            #expect(try await self.frameRate(of: take.url(of: video, output: .square)) == frameRate)
            #expect(try await self.frameRate(of: take.url(of: video, output: .appStorePreview)) == 30)
        }

        // For one render, whatever the setting.
        let other = frameRate == 60 ? 30 : 60
        let override = try await self.tapcap(arguments: ["overlay", take.folder.path, "--fps", "\(other)"])
        #expect(override.status == 0, "\(override.errors)")
        #expect(try await self.frameRate(of: take.combinedURL) == other)
        #expect(try await self.frameRate(of: take.url(of: .combined, output: .appStorePreview)) == 30)
    }

    @Test func mcpRendersACopyAndShowsIt() async throws {
        let file = try await self.makeFile()
        let take = try await self.makeTake(file: file, name: "2026-12-20 09.00.00", touches: 1, passed: true)
        try await self.makeRecording(url: take.recordingURL, width: 320, height: 640)
        let copy = self.home.appendingPathComponent("copy.mp4")
        let meta = #""_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28","io.modelcontextprotocol/clientCapabilities":{}}"#

        let render = try await self.tapcap(arguments: ["mcp"], input: [
            #"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"render_take","arguments":{"take":"\#(take.folder.path)","saveCopyTo":"\#(copy.path)","frameRate":30},\#(meta)}}"#
        ], answers: 1)
        #expect(render.output.contains("Rendered at 30 frames a second with preset"), "\(render.output)")
        #expect(FileManager.default.fileExists(atPath: copy.path))

        // One while the finger is down, and one after it lifts.
        let frames = try await self.tapcap(arguments: ["mcp"], input: [
            #"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"get_frames","arguments":{"take":"\#(take.folder.path)"},\#(meta)}}"#
        ], answers: 1)
        #expect(frames.output.components(separatedBy: "image/jpeg").count - 1 == 2, "\(frames.output.prefix(500))")
    }

    /// An AI agent gets the same guide from the MCP server as from the command its skill runs, and can turn on the
    /// clean status bar the guide asks for.
    @Test func mcpGivesTheGuideAndSetsTheStatusBar() async throws {
        let file = try await self.makeFile()
        let meta = #""_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28","io.modelcontextprotocol/clientCapabilities":{}}"#
        let mcp = try await self.tapcap(arguments: ["mcp"], input: [
            #"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"preview_guide",\#(meta)}}"#,
            #"{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"change_style","arguments":{"project":"\#(file.url.path)","statusBar":true},\#(meta)}}"#,
            #"{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"finger_script_guide",\#(meta)}}"#
        ], answers: 3)

        let guide = try await self.tapcap(arguments: ["guide"])
        #expect(guide.status == 0, "\(guide.errors)")

        // The script agents copy is the one the test bed records.
        let scripts = try await self.tapcap(arguments: ["guide", "finger-scripts"])
        let script = try String(contentsOf: self.repository.appendingPathComponent("TestBed/maestro/scripted/touches.js"), encoding: .utf8)
        #expect(scripts.output.contains(script.trimmingCharacters(in: .newlines)), "\(scripts.errors)")

        let texts = try mcp.output.split(separator: "\n").compactMap { line in
            let answer = try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any]
            let content = (answer?["result"] as? [String: Any])?["content"] as? [[String: Any]]
            return content?.first?["text"] as? String
        }
        #expect(texts.contains(guide.output.trimmingCharacters(in: .newlines)), "\(mcp.output.prefix(500))")
        #expect(texts.contains(scripts.output.trimmingCharacters(in: .newlines)))
        #expect(try TapCapFile.load(url: file.url).settings.overrideStatusBar)
    }

    /// An AI agent can only delete takes it recorded itself, so it can't lose the person's own.
    @Test func mcpWontDeleteATakeItDidntRecord() async throws {
        let file = try await self.makeFile()
        let take = try await self.makeTake(file: file, name: "2026-12-20 09.00.00", touches: 1, passed: true)
        let meta = #""_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28","io.modelcontextprotocol/clientCapabilities":{}}"#

        let delete = try await self.tapcap(arguments: ["mcp"], input: [
            #"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"delete_takes","arguments":{"takes":["\#(take.folder.path)"]},\#(meta)}}"#
        ], answers: 1)

        // The reason too, so that a request that failed some other way doesn't pass.
        #expect(delete.output.contains("Nothing was moved."), "\(delete.output)")
        #expect(FileManager.default.fileExists(atPath: take.folder.appendingPathComponent(Take.recordFileName).path))
    }

    @Test func deleteMovesTakesToTheTrash() async throws {
        let file = try await self.makeFile()
        let first = try await self.makeTake(file: file, name: "2026-12-20 09.00.00", touches: 0, passed: true)
        let second = try await self.makeTake(file: file, name: "2026-12-20 10.00.00", touches: 0, passed: true)

        let delete = try await self.tapcap(arguments: ["delete", first.folder.path, second.folder.path, "--json"])
        #expect(delete.status == 0, "\(delete.errors)")
        #expect(!FileManager.default.fileExists(atPath: first.folder.path))
        #expect(!FileManager.default.fileExists(atPath: second.folder.path))

        let events = delete.output.split(separator: "\n").compactMap { line in
            return CommandEvent.decode(line: String(line))
        }

        guard case .deleted(let trashed) = try #require(events.first) else {
            Issue.record("delete --json printed \(delete.output)")
            return
        }

        #expect(trashed.count == 2)

        for take in trashed {
            #expect(FileManager.default.fileExists(atPath: take.trashed))
        }
    }

    // MARK: - Projects

    // An Android project's tests are found in its code; Gradle only names the build variants.
    @Test(.enabled("Needs the Android SDK and a Java: listing Android tests asks the project's Gradle.") {
        return await AndroidSDK.isInstalled()
    })
    func testsListsAnAndroidProjectsTests() async throws {
        let project = self.repository.appendingPathComponent("TestBed/android")

        // Found from this process, whose home is the real one; tapcap's is the test's.
        let sdk = try #require(try AndroidSDK.folder())
        // No daemon, which would be left running after the tests.
        let tests = try await self.tapcap(arguments: ["tests", project.path],
                                          environment: ["ANDROID_HOME": sdk, "GRADLE_OPTS": "-Dorg.gradle.daemon=false"])
        #expect(tests.status == 0, "\(tests.errors)")

        let listed = tests.output.split(separator: "\n").map { line in
            return line.trimmingCharacters(in: .whitespaces)
        }

        #expect(listed == [
            ":app debug",
            "com.example.gestures.ComposeJourneyTest#journey",
            "com.example.gestures.EspressoTest#gestures",
            "com.example.gestures.FailingTest#likesThree",
            "com.example.gestures.JourneyTest#journey"
        ])
    }

    // MARK: - Style
    @Test func styleChangesTheProjectFile() async throws {
        let file = try await self.makeFile()
        let style = try await self.tapcap(arguments: ["style", file.url.path, "--preset", "pop", "--color", "#ff9500", "--effects", "neon,ripple", "--outputs", "square",
                                                      "--status-bar"])
        #expect(style.status == 0, "\(style.errors)")

        let changed = try TapCapFile.load(url: file.url).settings
        #expect(changed.style.presetName == "Pop")
        #expect(changed.style.color == "#FF9500")
        #expect(changed.style.isOn(effect: .neon) && changed.style.isOn(effect: .ripple))
        #expect(changed.outputs == [.square])
        #expect(changed.overrideStatusBar)

        // What isn't given stays as it is.
        #expect(try await self.tapcap(arguments: ["style", file.url.path, "--size", "\(changed.style.touchSize)"]).status == 0)
        #expect(try TapCapFile.load(url: file.url).settings == changed)

        // A mistake changes nothing.
        let mistake = try await self.tapcap(arguments: ["style", file.url.path, "--color", "#000000", "--effects", "sparkles"])
        #expect(mistake.status != 0)
        #expect(try TapCapFile.load(url: file.url).settings == changed)
    }

    // MARK: - MCP
    /// The server answers an app that speaks the newest protocol, and one that speaks the one before it. Everything
    /// it prints has to be the protocol's: one stray line and the app gives up on it.
    @Test func mcpAnswersInBothProtocols() async throws {
        let meta = #""_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28","io.modelcontextprotocol/clientCapabilities":{}}"#
        let newest = [
            #"{"jsonrpc":"2.0","id":1,"method":"tools/list","params":{\#(meta)}}"#,
            #"{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"list_styles",\#(meta)}}"#
        ]
        let older = [
            #"{"jsonrpc":"2.0","id":0,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{"name":"test","version":"1"}}}"#,
            #"{"jsonrpc":"2.0","method":"notifications/initialized"}"#,
            #"{"jsonrpc":"2.0","id":1,"method":"tools/list"}"#,
            #"{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"list_styles"}}"#
        ]

        for messages in [newest, older] {
            let run = try await self.tapcap(arguments: ["mcp"], input: messages, answers: messages.count { message in
                return message.contains(#""id""#)
            })
            #expect(run.status == 0, "\(run.errors)")

            let answers = try run.output.split(separator: "\n").map { line in
                return try #require(JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any], "Not the protocol: \(line)")
            }
            let results = Dictionary(uniqueKeysWithValues: answers.compactMap { answer in
                return (answer["id"] as? Int).map { id in
                    return (id, answer["result"] as? [String: Any] ?? [:])
                }
            })
            let tools = try #require(results[1]?["tools"] as? [[String: Any]])
            #expect(tools.contains { tool in
                return tool["name"] as? String == "record_take"
            })
            let content = try #require(results[2]?["content"] as? [[String: Any]])
            #expect((content.first?["text"] as? String)?.contains("ring.Filled") == true)
        }
    }

    // MARK: - Helpers

    /// Runs `tapcap` on this test's home folder.
    ///
    /// - Parameters:
    ///   - input: lines to send it.
    ///   - answers: how many lines to wait for before closing its input, as an app that asked for them does.
    ///   - interruptAt: press Ctrl-C once it has printed this.
    private func tapcap(arguments: [String], environment: [String: String] = [:], input: [String] = [], answers: Int = 0,
                        interruptAt: String? = nil) async throws -> Run {
        let process = Process()
        process.executableURL = Self.executable
        process.arguments = arguments
        process.currentDirectoryURL = self.repository
        var variables = ProcessInfo.processInfo.environment

        for (name, value) in environment {
            variables[name] = value
        }

        variables["CFFIXED_USER_HOME"] = self.home.path
        process.environment = variables

        let output = Pipe()
        let errors = Pipe()
        process.standardOutput = output
        process.standardError = errors
        process.standardInput = FileHandle.nullDevice
        let sending = Pipe()

        if !input.isEmpty {
            process.standardInput = sending
        }

        // Waits through a termination handler, which async code can't miss.
        let exited = AsyncStream<Void>.makeStream()
        process.terminationHandler = { finished in
            exited.continuation.finish()
        }

        try process.run()

        try sending.fileHandleForWriting.write(contentsOf: Data(input.map { line in
            return line + "\n"
        }.joined().utf8))
        var printed = Data()

        while printed.count(where: { byte in
            return byte == UInt8(ascii: "\n")
        }) < answers {
            let more = output.fileHandleForReading.availableData

            if more.isEmpty {
                break
            }

            printed.append(more)
        }

        if let interruptAt {
            while !String(decoding: printed, as: UTF8.self).contains(interruptAt) {
                let more = output.fileHandleForReading.availableData

                if more.isEmpty {
                    break
                }

                printed.append(more)
            }

            process.interrupt()
        }

        try sending.fileHandleForWriting.close()

        // Read before waiting, so a full pipe can't stop it.
        printed.append(output.fileHandleForReading.readDataToEndOfFile())
        let failed = errors.fileHandleForReading.readDataToEndOfFile()

        for await _ in exited.stream {
        }

        return Run(status: process.terminationStatus, output: String(decoding: printed, as: UTF8.self), errors: String(decoding: failed, as: UTF8.self))
    }

    /// The built `tapcap`, beside this test bundle.
    private static var executable: URL {
        return Bundle(for: BundleMarker.self).bundleURL.deletingLastPathComponent().appendingPathComponent("tapcap")
    }

    /// The TapCap file `tapcap` remembers, from this test's home folder only.
    private func rememberedFile() throws -> TapCapFile {
        let state = self.home.appendingPathComponent("Library/Application Support/TapCap/state.json")
        let last = try #require(TapCapState.load(from: state).lastFile, "tapcap remembered nothing in the test's home folder")
        return try TapCapFile.load(url: URL(fileURLWithPath: last))
    }

    /// The remembered file's takes folder, as `tapcap show` gives it. Not from the file here: its "~" would
    /// be this process's home, not the test's.
    private func takesFolder() async throws -> URL {
        let show = try await self.tapcap(arguments: ["show"])
        let line = try #require(show.output.split(separator: "\n").first { line in
            return line.hasPrefix("# Takes: ")
        }, "show printed \(show.output)")
        let folder = URL(fileURLWithPath: String(line.dropFirst("# Takes: ".count)))

        // Never anywhere but the test's own home.
        try #require(folder.path.hasPrefix(self.home.path), "The takes folder \(folder.path) isn't in the test's home folder")
        return folder
    }

    /// A TapCap file for the like flow, made by `tapcap edit`.
    private func makeFile() async throws -> TapCapFile {
        let flow = self.repository.appendingPathComponent("TestBed/maestro/like.yaml")
        let edit = try await self.tapcap(arguments: ["edit", flow.path], environment: ["EDITOR": "true"])
        try #require(edit.status == 0, "\(edit.errors)")
        return try self.rememberedFile()
    }

    /// A take as `tapcap take` leaves it, without its videos.
    @discardableResult
    private func makeTake(file: TapCapFile, name: String, touches: Int, passed: Bool) async throws -> Take {
        let folder = try await self.takesFolder().appendingPathComponent(name)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let taps = (0..<touches).map { index in
            let point = VideoPoint(x: 160, y: 200 + Double(index) * 100)
            return Touch(kind: .tap, start: 0.2 + Double(index) * 0.3, from: point, to: point, move: 0)
        }
        let record = TakeRecord(tapCapFile: file.url.path, flow: file.flowURL.path,
                                device: TakeDevice(device: SimulatorDevice(udid: "UDID", name: "iPhone", deviceType: "type")), scale: 2,
                                recordingStart: Date(), driverLog: nil, touches: taps, passed: passed,
                                runnerVersion: "2.14.0", deviceToolVersion: "27.2", tapCapVersion: TapCapVersion.current, settings: file.settings)
        let take = Take(folder: folder, record: record)
        try take.save()
        return take
    }

    /// A one-second recording of a plain gray screen.
    private func makeRecording(url: URL, width: Int, height: Int) async throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height
        ])
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)

        for frame in 0..<30 {
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(for: .milliseconds(5))
            }

            var buffer: CVPixelBuffer?
            CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, nil, &buffer)
            let pixels = try #require(buffer)
            CVPixelBufferLockBaseAddress(pixels, [])
            memset(CVPixelBufferGetBaseAddress(pixels), 0x80, CVPixelBufferGetDataSize(pixels))
            CVPixelBufferUnlockBaseAddress(pixels, [])
            adaptor.append(pixels, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 30))
        }

        input.markAsFinished()
        await writer.finishWriting()
        try #require(writer.status == .completed, "\(String(describing: writer.error))")
    }

    private func frameRate(of url: URL) async throws -> Int? {
        let track = try await AVURLAsset(url: url).loadTracks(withMediaType: .video).first
        return try await (track?.load(.nominalFrameRate)).map { rate in
            return Int(rate.rounded())
        }
    }

    private func size(of url: URL) async throws -> CGSize? {
        let track = try await AVURLAsset(url: url).loadTracks(withMediaType: .video).first
        return try await track?.load(.naturalSize)
    }
}

/// Finds the test bundle, which the built `tapcap` sits beside.
private final class BundleMarker {
}
