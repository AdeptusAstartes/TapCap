//
//  MissingTool.swift
//  Adept
//
//  Created on 12/17/26.
//

import Foundation

/// A tool a runner needs that isn't installed on this Mac. Adept never installs it: it says so, and where
/// to get it.
public struct MissingTool: Equatable, Sendable {
    public var name: String
    public var installPage: URL

    public init(name: String, installPage: URL) {
        self.name = name
        self.installPage = installPage
    }
}
