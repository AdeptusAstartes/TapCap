//
//  AdeptVersion.swift
//  Adept
//
//  Created on 12/17/26.
//

import Foundation

public enum AdeptVersion {
    public static let current = "0.1.0"

    /// The Xcode versions Adept has been tested with. Others get a warning but still run.
    public static let testedXcodeVersions = ["27.2"]

    /// "27.2" from `xcodebuild -version`.
    public static func xcode() async -> String {
        guard let output = try? await Shell.run(executable: "/usr/bin/xcodebuild", arguments: ["-version"]) else {
            return "unknown"
        }

        let first = output.split(whereSeparator: \.isNewline).first ?? ""
        return first.replacingOccurrences(of: "Xcode ", with: "").trimmingCharacters(in: .whitespaces)
    }
}
