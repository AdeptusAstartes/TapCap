//
//  TapCapVersion.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

public enum TapCapVersion {

    /// TapCap's version, for the app and the command-line tool alike. It's set in one place, the Xcode
    /// project (MARKETING_VERSION), and read from the app that's running, or that `tapcap` is inside.
    /// A `tapcap` built by itself, with `swift build`, isn't a release and has no number.
    public static let current = Self.appVersion(executable: Bundle.main.executableURL) ?? "development build"

    /// The version of the app an executable is in: `TapCap.app/Contents/MacOS/TapCap` or
    /// `TapCap.app/Contents/Helpers/tapcap`, which may be run through a symlink such as `/usr/local/bin/tapcap`.
    static func appVersion(executable: URL?) -> String? {
        return self.app(executable: executable).flatMap { app in
            return Bundle(url: app)?.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        }
    }

    /// The app an executable is in, or nil if it isn't in one.
    public static func app(executable: URL? = Bundle.main.executableURL) -> URL? {
        guard let contents = executable?.resolvingSymlinksInPath().deletingLastPathComponent().deletingLastPathComponent(),
              contents.lastPathComponent == "Contents" else {
            return nil
        }

        return contents.deletingLastPathComponent()
    }

    /// "27.2" from `xcodebuild -version`.
    public static func xcode() async -> String {
        return await self.installedXcode() ?? "unknown"
    }

    /// The version of the Xcode in use, or nil when there's none: not installed, or only the command
    /// line tools selected (`xcodebuild` then fails).
    public static func installedXcode() async -> String? {
        guard let output = try? await Shell.run(executable: "/usr/bin/xcodebuild", arguments: ["-version"]) else {
            return nil
        }

        let first = output.split(whereSeparator: \.isNewline).first ?? ""
        return first.replacingOccurrences(of: "Xcode ", with: "").trimmingCharacters(in: .whitespaces)
    }
}
