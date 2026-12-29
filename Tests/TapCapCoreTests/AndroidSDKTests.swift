//
//  AndroidSDKTests.swift
//  TapCap
//
//  Created on 12/29/26.
//

import Foundation
import Testing
@testable import TapCapCore

/// Choosing an Android SDK. The SDKs are stand-ins: folders with an adb that does nothing.
struct AndroidSDKTests {

    @Test func theChosenOneIsUsed() throws {
        let sdk = try self.makeSDK()
        #expect(try AndroidSDK.folder(chosen: sdk) == sdk)
        #expect(try AndroidSDK.tool(name: "adb", folder: "platform-tools", chosen: sdk) == "\(sdk)/platform-tools/adb")
    }

    /// Never another one in its place, for the whole SDK or for one tool, even on a Mac that has one.
    @Test func whatTheChosenOneLacksIsAnError() throws {
        let sdk = try self.makeSDK()
        #expect(throws: AndroidSDKError.self) {
            try AndroidSDK.tool(name: "emulator", folder: "emulator", chosen: sdk)
        }

        #expect(throws: AndroidSDKError.self) {
            try AndroidSDK.folder(chosen: "/nowhere/sdk")
        }
    }

    private func makeSDK() throws -> String {
        let sdk = FileManager.default.temporaryDirectory.appendingPathComponent("sdk-\(UUID().uuidString)")
        let tools = sdk.appendingPathComponent("platform-tools")
        try FileManager.default.createDirectory(at: tools, withIntermediateDirectories: true)
        let adb = tools.appendingPathComponent("adb")
        try "#!/bin/sh\n".write(to: adb, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: adb.path)
        return sdk.path
    }
}
