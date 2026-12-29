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

    private func makeProgram(printing line: String) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("maestro-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let program = folder.appendingPathComponent("maestro")
        try "#!/bin/sh\necho '\(line)'\n".write(to: program, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: program.path)
        return program
    }
}
