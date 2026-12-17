//
//  AdeptState.swift
//  Adept
//
//  Created on 12/15/26.
//

import Foundation

/// What Adept remembers between runs, shared by the CLI and the app: the last Adept file used,
/// the app's last folder or project, and the app's recent ones, in
/// `~/Library/Application Support/Adept/state.json`.
public struct AdeptState: Codable, Sendable {

    /// How many recent places the app keeps.
    public static let recentLimit = 10

    public var lastFile: String?
    public var lastWorkspace: String?

    /// What the app opened recently (folders, projects, flows, Adept files), newest first.
    public var recentPlaces: [String]?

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

    /// Forgets what the app had open, so it opens to nothing next time (recent places stay).
    public static func forget() {
        var state = Self.load()
        state.lastFile = nil
        state.lastWorkspace = nil
        state.save()
    }

    /// Puts a place at the top of the recent list.
    public static func remember(recent place: URL) {
        var state = Self.load()
        var places = (state.recentPlaces ?? []).filter { path in
            return path != place.path
        }

        places.insert(place.path, at: 0)
        state.recentPlaces = Array(places.prefix(Self.recentLimit))
        state.save()
    }

    public static func clearRecentPlaces() {
        var state = Self.load()
        state.recentPlaces = []
        state.save()
    }

    public func save() {
        try? FileManager.default.createDirectory(at: Self.url.deletingLastPathComponent(), withIntermediateDirectories: true)

        if let data = try? JSONEncoder().encode(self) {
            try? data.write(to: Self.url, options: .atomic)
        }
    }
}
