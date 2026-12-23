//
//  ToolVersion.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

/// A tool TapCap depends on (Xcode, Maestro), and its version, which is saved with each take: TapCap reads logs
/// whose wording can change with any release.
public struct ToolVersion: Equatable, Sendable {

    /// The tool's name, for messages: "Maestro".
    public var title: String
    public var version: String
}
