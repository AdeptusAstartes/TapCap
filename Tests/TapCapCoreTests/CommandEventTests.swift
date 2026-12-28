//
//  CommandEventTests.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation
import Testing
@testable import TapCapCore

struct CommandEventTests {

    private func roundTrip(event: CommandEvent) throws -> CommandEvent? {
        let line = try event.encoded()
        #expect(!line.contains("\n"))
        return CommandEvent.decode(line: line)
    }

    // The recording's start is the touches' sync point, so it can't lose its milliseconds.
    @Test func recordingStartKeepsItsMilliseconds() throws {
        let start = Date(timeIntervalSince1970: 1_000_000.125)

        guard case .recordingStarted(let time) = try self.roundTrip(event: .recordingStarted(start)) else {
            Issue.record("It came back as another event.")
            return
        }

        #expect(time == start)
    }

    @Test func touchKeepsItsID() throws {
        let point = VideoPoint(x: 10, y: 20)
        let touch = Touch(kind: .tap, start: 1.5, from: point, to: point, move: 0)

        guard case .touch(let found, let id) = try self.roundTrip(event: .touch(touch, id: 7)) else {
            Issue.record("It came back as another event.")
            return
        }

        #expect(found == touch)
        #expect(id == 7)
    }

    // Stopped, passed, and failed are three different things.
    @Test func stoppedTakeHasNoResult() throws {
        let folder = URL(fileURLWithPath: "/takes/2026-12-17 10.00.00")

        guard case .recorded(let found, let passed) = try self.roundTrip(event: .recorded(folder: folder, passed: nil)) else {
            Issue.record("It came back as another event.")
            return
        }

        #expect(found.path == folder.path)
        #expect(passed == nil)
    }

    @Test func stoppedPreviewHasNoResult() throws {
        guard case .previewed(let passed) = try self.roundTrip(event: .previewed(passed: nil)) else {
            Issue.record("It came back as another event.")
            return
        }

        #expect(passed == nil)
    }

    @Test func outputWithLineBreaksStaysOnOneLine() throws {
        guard case .error(let message) = try self.roundTrip(event: .error("One\nTwo")) else {
            Issue.record("It came back as another event.")
            return
        }

        #expect(message == "One\nTwo")
    }

    @Test func otherLinesAreNotEvents() {
        #expect(CommandEvent.decode(line: "Building…") == nil)
        #expect(CommandEvent.decode(line: "") == nil)
    }
}
