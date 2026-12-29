//
//  Gradle.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

public struct GradleError: Error, CustomStringConvertible {

    /// What Gradle said went wrong.
    public var problem: String

    public var description: String {
        return "Gradle failed: \(self.problem)"
    }
}

/// Runs an Android project's own Gradle (`gradlew`), the way Android Studio and the command line do.
/// The project's source code isn't changed; Gradle writes its usual build files.
struct Gradle: Sendable {

    /// The folder with `gradlew`.
    let project: URL

    static func isProject(url: URL) -> Bool {
        return FileManager.default.fileExists(atPath: url.appendingPathComponent("gradlew").path)
    }

    /// Runs Gradle and returns its output. Cancelling the task stops it.
    ///
    /// - Parameters:
    ///   - device: the only device Gradle may use, by its adb serial number. Otherwise it installs on
    ///     every one that's connected.
    ///   - line: gets each line of output as it comes.
    @discardableResult
    func run(arguments: [String], device: String? = nil, line: @escaping @Sendable (String) -> Void = { text in
    }) async throws -> String {
        let output = GradleOutput()
        let gradlew = self.project.appendingPathComponent("gradlew").path

        // Through env for the variables, and sh because gradlew isn't always marked as executable.
        let process = StreamingProcess(executable: "/usr/bin/env", arguments: try await Self.variables(device: device)
                                       + ["/bin/sh", gradlew, "--project-dir", self.project.path, "--console=plain"] + arguments)

        try process.start { text in
            output.add(line: text)
            line(text)
        }

        let status = await withTaskCancellationHandler {
            return await process.wait()
        } onCancel: {
            process.interrupt()
        }

        try Task.checkCancellation()

        if status != 0 {
            throw GradleError(problem: Self.problem(output: output.text()))
        }

        return output.text()
    }

    /// The part of a failed build's output that says why: between "* What went wrong:" and the advice
    /// after it ("* Try:").
    static func problem(output: String) -> String {
        guard let start = output.range(of: "* What went wrong:\n") else {
            return output.split(separator: "\n").suffix(20).joined(separator: "\n")
        }

        let rest = output[start.upperBound...]
        let end = rest.range(of: "\n* ")?.lowerBound ?? rest.endIndex
        return rest[..<end].trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// What Gradle needs that an app started from Finder doesn't have: where the SDK is, and a Java. An SDK chosen in
    /// Settings replaces the environment's, but a project's own local.properties still comes first.
    /// Android Studio comes with one, for when there's no other.
    private static func variables(device: String?) async throws -> [String] {
        let environment = ProcessInfo.processInfo.environment
        var variables: [String] = []

        if let device {
            variables.append("ANDROID_SERIAL=\(device)")
        }

        if let sdk = try AndroidSDK.folder() {
            variables.append("ANDROID_HOME=\(sdk)")

            // The older name for the same thing. Gradle fails if the two differ.
            if environment["ANDROID_SDK_ROOT"] != nil {
                variables.append("ANDROID_SDK_ROOT=\(sdk)")
            }
        }

        if environment["JAVA_HOME"] == nil, await Self.installedJava() == nil, let java = Self.androidStudioJava() {
            variables.append("JAVA_HOME=\(java)")
        }

        return variables
    }

    /// Whether there's a Java for Gradle: one named by JAVA_HOME, the Mac's own, or Android Studio's.
    static func hasJava() async -> Bool {
        if ProcessInfo.processInfo.environment["JAVA_HOME"] != nil {
            return true
        }

        if await Self.installedJava() != nil {
            return true
        }

        return Self.androidStudioJava() != nil
    }

    /// The Java installed on the Mac, as `java_home` finds it; nil without one.
    private static func installedJava() async -> String? {
        return try? await Shell.run(executable: "/usr/libexec/java_home", arguments: [])
    }

    private static func androidStudioJava() -> String? {
        return ["/Applications", "\(FileManager.default.homeDirectoryForCurrentUser.path)/Applications"].map { folder in
            return "\(folder)/Android Studio.app/Contents/jbr/Contents/Home"
        }.first { path in
            return FileManager.default.fileExists(atPath: path)
        }
    }
}

/// Everything Gradle has printed, added to from any thread.
private final class GradleOutput: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []

    func add(line: String) {
        self.lock.withLock {
            self.lines.append(line)
        }
    }

    func text() -> String {
        return self.lock.withLock {
            return self.lines.joined(separator: "\n")
        }
    }
}
