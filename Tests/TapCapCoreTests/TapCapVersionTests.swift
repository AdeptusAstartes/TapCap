//
//  TapCapVersionTests.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation
import Testing
@testable import TapCapCore

struct TapCapVersionTests {

    // The command-line tool has the version of the app it's in, even run through a symlink.
    @Test func toolHasItsAppsVersion() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("tapcap-tests-\(UUID().uuidString)")
        let contents = folder.appendingPathComponent("TapCap.app/Contents")
        let tool = contents.appendingPathComponent("Helpers/tapcap")
        let link = folder.appendingPathComponent("tapcap")
        try FileManager.default.createDirectory(at: tool.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: tool)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: tool)
        let info = try PropertyListSerialization.data(fromPropertyList: ["CFBundleShortVersionString": "3.2.1"], format: .xml, options: 0)
        try info.write(to: contents.appendingPathComponent("Info.plist"))

        #expect(TapCapVersion.appVersion(executable: tool) == "3.2.1")
        #expect(TapCapVersion.appVersion(executable: link) == "3.2.1")
    }

    @Test func toolBuiltByItselfHasNoVersion() {
        #expect(TapCapVersion.appVersion(executable: URL(fileURLWithPath: "/usr/bin/true")) == nil)
        #expect(TapCapVersion.appVersion(executable: nil) == nil)
    }
}
