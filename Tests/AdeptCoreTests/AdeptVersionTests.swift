//
//  AdeptVersionTests.swift
//  Adept
//
//  Created on 12/17/26.
//

import Foundation
import Testing
@testable import AdeptCore

struct AdeptVersionTests {

    // The command-line tool has the version of the app it's in, even run through a symlink.
    @Test func toolHasItsAppsVersion() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("adept-tests-\(UUID().uuidString)")
        let contents = folder.appendingPathComponent("Adept.app/Contents")
        let tool = contents.appendingPathComponent("Helpers/adept")
        let link = folder.appendingPathComponent("adept")
        try FileManager.default.createDirectory(at: tool.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: tool)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: tool)
        let info = try PropertyListSerialization.data(fromPropertyList: ["CFBundleShortVersionString": "3.2.1"], format: .xml, options: 0)
        try info.write(to: contents.appendingPathComponent("Info.plist"))

        #expect(AdeptVersion.appVersion(executable: tool) == "3.2.1")
        #expect(AdeptVersion.appVersion(executable: link) == "3.2.1")
    }

    @Test func toolBuiltByItselfHasNoVersion() {
        #expect(AdeptVersion.appVersion(executable: URL(fileURLWithPath: "/usr/bin/true")) == nil)
        #expect(AdeptVersion.appVersion(executable: nil) == nil)
    }
}
