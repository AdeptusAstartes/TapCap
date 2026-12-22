//
//  CommandLineToolManager.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

/// Where the `tapcap` command stands on this Mac.
enum CommandLineToolStatus: Equatable {

    /// It runs the copy inside this app.
    case installed

    /// Not installed.
    case notInstalled

    /// It runs another copy of TapCap, at this path. Installing points it at this one.
    case elsewhere(String)

    /// This copy of TapCap can't install it: it's running from its disk image, or from where macOS put it
    /// to open it from there (App Translocation). Either way it disappears, and the link with it.
    case cantInstallHere

    /// Something that isn't a link to TapCap is already at `/usr/local/bin/tapcap`; TapCap won't replace it.
    case blocked
}

/// Puts the `tapcap` command on the PATH: a link at `/usr/local/bin/tapcap` to the copy inside this app,
/// so updating the app updates the command. Homebrew's cask makes its own link instead, which counts
/// as installed too. Not a singleton: it keeps no state.
final class CommandLineToolManager {
    private static let link = URL(fileURLWithPath: "/usr/local/bin/tapcap")

    /// Where Homebrew links commands on Apple silicon; on Intel it uses `/usr/local/bin`.
    private static let homebrewLink = URL(fileURLWithPath: "/opt/homebrew/bin/tapcap")

    /// The copy inside this app.
    private var helper: URL {
        return Bundle.main.bundleURL.appending(path: "Contents/Helpers/tapcap")
    }

    func status() -> CommandLineToolStatus {
        let ownLink = Self.destination(of: Self.link)

        // Either link running this copy means `tapcap` is this app's.
        for destination in [ownLink, Self.destination(of: Self.homebrewLink)] {
            if destination == self.helper.resolvingSymlinksInPath().path {
                return .installed
            }
        }

        if !Bundle.main.staysInPlace {
            return .cantInstallHere
        }

        if let ownLink {
            return .elsewhere(ownLink)
        }

        if FileManager.default.fileExists(atPath: Self.link.path) {
            return .blocked
        }

        return .notInstalled
    }

    /// Makes the link, asking for an administrator's password: `/usr/local/bin` belongs to the system.
    /// Throws `CancellationError` if the person cancels the password prompt.
    func install() async throws {
        // The path and the prompt go in as arguments, so no quoting in them can change the command.
        let script = [
            "on run arguments",
            "do shell script \"mkdir -p /usr/local/bin && ln -sfn \" & quoted form of (item 1 of arguments) & \" /usr/local/bin/tapcap\" "
                + "with prompt (item 2 of arguments) with administrator privileges",
            "end run"
        ]
        let arguments = script.flatMap { line in
            return ["-e", line]
        } + [self.helper.path, String(localized: .welcomeCliPasswordPrompt)]

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = arguments
        let errors = Pipe()
        process.standardError = errors
        process.standardOutput = FileHandle.nullDevice

        // Reported by the termination handler, never waitUntilExit() (see Shell.run).
        let status = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Int32, Error>) in
            process.terminationHandler = { finished in
                continuation.resume(returning: finished.terminationStatus)
            }

            do {
                try process.run()
            } catch {
                process.terminationHandler = nil
                continuation.resume(throwing: error)
            }
        }

        if status == 0 {
            return
        }

        let message = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)

        // -128 is AppleScript's "User canceled."
        if message.contains("-128") {
            throw CancellationError()
        }

        throw CommandLineToolError.installFailed(message.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// Where a link at `url` leads, all the way, or nil if there's no link there.
    private static func destination(of url: URL) -> String? {
        guard (try? FileManager.default.destinationOfSymbolicLink(atPath: url.path)) != nil else {
            return nil
        }

        return url.resolvingSymlinksInPath().path
    }

}

extension Bundle {

    /// Whether this copy of the app stays where it is: anywhere but a read-only volume (its disk image) or a
    /// translocated copy. A copy anywhere else can be linked to; if it moves later, the link is found pointing
    /// elsewhere and can be pointed at the new place.
    var staysInPlace: Bool {
        if self.bundleURL.path.contains("/AppTranslocation/") {
            return false
        }

        let readOnly = try? self.bundleURL.resourceValues(forKeys: [.volumeIsReadOnlyKey]).volumeIsReadOnly
        return readOnly != true
    }
}

enum CommandLineToolError: Error, CustomStringConvertible {
    case installFailed(String)

    var description: String {
        switch self {
        case .installFailed(let message):
            return String(localized: .errorInstallCLI(reason: message))
        }
    }
}
