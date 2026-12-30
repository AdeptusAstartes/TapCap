//
//  MaestroTests.swift
//  TapCap
//
//  Created on 12/29/26.
//

import Foundation
import Testing
@testable import TapCapCore

/// Choosing which Maestro runs flows. The programs are stand-ins: small scripts that print a line.
struct MaestroTests {

    @Test func theChosenOneIsUsed() async throws {
        let program = try self.makeProgram(printing: "2.15.0-SNAPSHOT")
        #expect(try Maestro.executable(chosen: program.path) == program.path)
        #expect(try await Maestro.version(executable: program.path) == "2.15.0-SNAPSHOT")
    }

    /// Never another one in its place, even where Maestro is installed.
    @Test func aChosenOneThatIsGoneIsAnError() {
        #expect {
            try Maestro.executable(chosen: "/nowhere/maestro")
        } throws: { error in
            return String(describing: error).contains("/nowhere/maestro")
        }
    }

    @Test func anotherProgramIsRefused() async throws {
        let program = try self.makeProgram(printing: "Hello")
        await #expect(throws: MaestroError.self) {
            try await Maestro.version(executable: program.path)
        }
    }

    /// The server is only started for flows that use it, however deep in them that is.
    @Test(arguments: [
        ("- tapOn: Like", false),
        ("- evalScript: ${http.get('http://127.0.0.1:' + TAPCAP_TOUCH_PORT)}", true),
        ("- runScript: scripts/drag.js", true),
        ("- runScript:\n    file: 'scripts/drag.js'\n    env:\n      X: 1", true),
        ("- runFlow: {file: \"flows/drags.yaml\", env: {X: 1}}", true),
        ("- runFlow: flows/loop.yaml", false),
        ("- runScript: scripts/missing.js", false)
    ])
    func knowsWhichFlowsMoveTheFinger(step: String, uses: Bool) throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("flows-\(UUID().uuidString)")
        let files = [
            "main.yaml": "appId: com.example.app\n---\n\(step)\n",
            "scripts/drag.js": "http.post('http://127.0.0.1:' + TAPCAP_TOUCH_PORT)\n",
            "flows/drags.yaml": "appId: com.example.app\n---\n- runScript: ../scripts/drag.js\n",
            "flows/loop.yaml": "appId: com.example.app\n---\n- runFlow: loop.yaml\n"
        ]

        for (path, text) in files {
            let url = folder.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try text.write(to: url, atomically: true, encoding: .utf8)
        }

        #expect(MaestroTouchServer.isUsed(by: folder.appendingPathComponent("main.yaml")) == uses)
    }

    private func makeProgram(printing line: String) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("maestro-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let program = folder.appendingPathComponent("maestro")
        try "#!/bin/sh\necho '\(line)'\n".write(to: program, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: program.path)
        return program
    }
}
