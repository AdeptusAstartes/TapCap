//
//  AdeptState.swift
//  Adept
//
//  Created on 12/15/26.
//

import Foundation

/// What Adept remembers between runs, shared by the CLI and the app: the last Adept file used,
/// and the app's last Maestro workspace, in `~/Library/Application Support/Adept/state.json`.
public struct AdeptState: Codable, Sendable {
    public var lastFile: String?
    public var lastWorkspace: String?

    public static var url: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("Adept/state.json")
    }

    public init() {
    }

    public static func load() -> AdeptState {
        guard let data = try? Data(contentsOf: Self.url), let state = try? JSONDecoder().decode(AdeptState.self, from: data) else {
            return AdeptState()
        }

        return state
    }

    /// Remembers a file for the next bare command, and for the app's next launch.
    public static func remember(file: URL) {
        var state = Self.load()
        state.lastFile = file.path
        state.save()
    }

    /// Remembers the workspace the app has open (nil for a single flow).
    public static func remember(workspace: URL?) {
        var state = Self.load()
        state.lastWorkspace = workspace?.path
        state.save()
    }

    public func save() {
        try? FileManager.default.createDirectory(at: Self.url.deletingLastPathComponent(), withIntermediateDirectories: true)

        if let data = try? JSONEncoder().encode(self) {
            try? data.write(to: Self.url, options: .atomic)
        }
    }
}
