//
//  TapCapState.swift
//  TapCap
//
//  Created on 12/15/26.
//

import Foundation

/// What TapCap remembers between runs, shared by the CLI and the app: the last TapCap file used,
/// the app's last folder or project, its recent ones, where each project's TapCap file is, and how
/// fast videos are rendered, in `~/Library/Application Support/TapCap/state.json`.
public struct TapCapState: Codable, Sendable {

    /// How many recent places the app keeps.
    public static let recentLimit = 10

    public var lastFile: String?
    public var lastWorkspace: String?

    /// What the app opened recently (folders, projects, flows, TapCap files), newest first.
    public var recentPlaces: [String]?

    /// Each project's TapCap file, by the path of what was opened.
    public var tapCapFiles: [String: String]?

    /// The folders the last manual recording's TapCap file, and the last new project's takes, were put in,
    /// offered for the next one.
    public var tapCapFilesFolder: String?
    public var takesFolder: String?

    /// Whether videos are rendered at 60 frames a second, which they are unless it's been turned off. It's set in the
    /// app's Settings, and it's here rather than in the app's preferences so that `tapcap`, and AI agents through it,
    /// render the same way.
    public var rendersAt60: Bool?

    /// Whether the app shows what AI agents record, which it does unless it's been turned off. The MCP server has to
    /// see it, so it's here too.
    public var showsAgentTakes: Bool?

    /// The `maestro` chosen in the app's Settings, or nil to find it. It's here for the same reason: a take has to run
    /// the same Maestro however it's started.
    public var maestroPath: String?

    /// The Android SDK's folder chosen there, or nil to find it.
    public var androidSDKPath: String?

    /// The frame rate to render at.
    public var frameRate: Int {
        return self.rendersAt60 == false ? 30 : 60
    }

    public static var url: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("TapCap/state.json")
    }

    public init() {
    }

    public static func load(from url: URL = Self.url) -> TapCapState {
        guard let data = try? Data(contentsOf: url), let state = try? JSONDecoder().decode(TapCapState.self, from: data) else {
            return TapCapState()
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

    public static func remember(rendersAt60: Bool) {
        var state = Self.load()
        state.rendersAt60 = rendersAt60
        state.save()
    }

    public static func remember(showsAgentTakes: Bool) {
        var state = Self.load()
        state.showsAgentTakes = showsAgentTakes
        state.save()
    }

    /// Nil goes back to finding it.
    public static func remember(maestroPath: String?) {
        var state = Self.load()
        state.maestroPath = maestroPath
        state.save()
    }

    /// Nil goes back to finding it.
    public static func remember(androidSDKPath: String?) {
        var state = Self.load()
        state.androidSDKPath = androidSDKPath
        state.save()
    }

    public static func clearRecentPlaces() {
        var state = Self.load()
        state.recentPlaces = []
        state.save()
    }

    public func save(to url: URL = Self.url) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)

        if let data = try? JSONEncoder().encode(self) {
            try? data.write(to: url, options: .atomic)
        }
    }
}
