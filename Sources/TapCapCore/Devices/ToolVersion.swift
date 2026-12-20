//
//  ToolVersion.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

/// A tool TapCap depends on (Xcode, Maestro), and its version. TapCap reads logs whose wording can change
/// with any release, so an untested version gets a warning. It still runs.
public struct ToolVersion: Equatable, Sendable {

    /// The tool's name, for messages: "Maestro".
    public var title: String
    public var version: String

    /// The versions TapCap has been tested with.
    public var tested: [String]

    /// What to tell the person about an untested version, or nil.
    public var warning: String? {
        if self.tested.contains(self.version) {
            return nil
        }

        return "TapCap hasn't been tested with \(self.title) \(self.version) (tested: \(self.testedList))."
    }

    /// The tested versions, for messages: "27.1, 27.2".
    public var testedList: String {
        return self.tested.joined(separator: ", ")
    }

    public init(title: String, version: String, tested: [String]) {
        self.title = title
        self.version = version
        self.tested = tested
    }
}
