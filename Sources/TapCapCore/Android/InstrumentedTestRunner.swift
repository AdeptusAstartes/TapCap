//
//  InstrumentedTestRunner.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

public enum InstrumentedTestError: Error, CustomStringConvertible {
    case noInputTracing(String)
    case notInstalled(String)

    public var description: String {
        switch self {
        case .noInputTracing(let name):
            return "Android doesn't show this test's touches on \(name), because it has a Google Play system image. Use an emulator with a Google APIs image."

        case .notInstalled(let id):
            return "The test app (\(id)) was built, but it isn't on the emulator."
        }
    }
}

/// Runs an Android instrumented test (UI Automator or Espresso). The project's own Gradle builds and
/// installs the app and its tests before recording starts, so the build isn't in the video. Then
/// `am instrument` runs only the chosen test or class, as Android Studio's run button does.
public final class InstrumentedTestRunner: TestRunner, @unchecked Sendable {

    /// What to say about a take Android saw no touches in.
    static let noTouches = "Android saw no touches. If this test uses Compose's own test tools (performClick, performTouchInput), TapCap can't see its touches, and it runs too fast to watch. Use UI Automator or Maestro for the video instead."

    private let project: URL
    private let module: String
    private let variant: String
    private let test: String
    private let lock = NSLock()
    private var instrumentation: Instrumentation?

    public var platforms: [DevicePlatform] {
        return RunnerKind.instrumented.platforms
    }

    public var builds: Bool {
        return true
    }

    /// - Parameters:
    ///   - project: the folder with the project's `gradlew`.
    ///   - module: the module with the test, as Gradle names it: ":app".
    ///   - variant: the build to test: "debug".
    ///   - test: "com.example.app.JourneyTest#journey", or only the class for all of its tests.
    public init(project: URL, module: String, variant: String, test: String) {
        self.project = project
        self.module = module
        self.variant = variant
        self.test = test
    }

    public func checkTarget() throws {
        if !AndroidProjectManager().isProject(url: self.project) {
            throw AndroidProjectError.notAProject(self.project)
        }
    }

    /// What runs the test is part of Android, so the emulator's version is the one that matters.
    public func toolVersion(device: any Device) async throws -> ToolVersion {
        return try await device.toolVersion()
    }

    public func build(device: any Device, line: @escaping @Sendable (String) -> Void) async throws {
        guard await Emulator.hasInputTracing(serial: device.id) else {
            throw InstrumentedTestError.noInputTracing(device.name)
        }

        let manager = AndroidProjectManager()
        let tasks = try await manager.installTasks(project: self.project, module: self.module, variant: self.variant)
        try await Gradle(project: self.project).run(arguments: tasks, device: device.id, line: line)

        let testApp = try await manager.testAppID(project: self.project, module: self.module, variant: self.variant)
        let installed = try await AndroidSDK.shell(serial: device.id, command: "pm list instrumentation")

        guard let instrumentation = Instrumentation(testApp: testApp, list: installed) else {
            throw InstrumentedTestError.notInstalled(testApp)
        }

        self.lock.withLock {
            self.instrumentation = instrumentation
        }
    }

    public func makeRun(device: any Device) throws -> any TestRun {
        let built = self.lock.withLock {
            return self.instrumentation
        }

        guard let built else {
            throw InstrumentedTestError.notInstalled(self.module)
        }

        return try InstrumentedTestRun(serial: device.id, instrumentation: built, test: self.test)
    }
}

/// A test app on an emulator, as `pm list instrumentation` lists it:
/// "instrumentation:com.example.app.test/androidx.test.runner.AndroidJUnitRunner (target=com.example.app)".
struct Instrumentation: Equatable {

    /// The test app and what runs its tests.
    var component: String

    /// The app being tested. The tests run inside it.
    var target: String

    init?(testApp: String, list: String) {
        for line in list.split(whereSeparator: \.isNewline) {
            if let match = line.wholeMatch(of: /instrumentation:(([^\/]+)\/\S+) \(target=(\S+)\)\s*/), match.2 == testApp {
                self.component = String(match.1)
                self.target = String(match.3)
                return
            }
        }

        return nil
    }
}

/// One `am instrument`. It exits with 0 whatever happens, so what it prints says whether the test passed.
/// It runs with `-r`, which reports each test as it starts, so recording can wait for the test itself rather
/// than the test app starting up (`announcesTest`).
final class InstrumentedTestRun: TestRun, @unchecked Sendable {
    private let serial: String
    private let target: String
    private let process: StreamingProcess
    private let lock = NSLock()
    private var passed = false

    init(serial: String, instrumentation: Instrumentation, test: String) throws {
        self.serial = serial
        self.target = instrumentation.target

        self.process = StreamingProcess(executable: try AndroidSDK.adb(), arguments: [
            "-s", serial, "shell", "am instrument -w -r \(Self.choice(test: test)) \(instrumentation.component)"
        ])
    }

    /// The arguments that choose a test, or a class's tests, quoted for the emulator's shell.
    ///
    /// A test that runs several times, with different values, is several tests to Android: "adds[1]",
    /// "adds[2]". Its plain name matches none of them, so a test is chosen by a pattern that allows for that.
    static func choice(test: String) -> String {
        func quoted(text: String) -> String {
            return "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'"
        }

        guard let hash = test.firstIndex(of: "#") else {
            return "-e class \(quoted(text: test))"
        }

        let pattern = "^\(NSRegularExpression.escapedPattern(for: test))(\\[.*\\])?$"
        return "-e class \(quoted(text: String(test[..<hash]))) -e tests_regex \(quoted(text: pattern))"
    }

    func start(line: @escaping @Sendable (String) -> Void) throws {
        try self.process.start { [weak self] text in
            if Self.saysPassed(line: text) {
                self?.markPassed()
            }

            line(text)
        }
    }

    /// Stops the app too: the test runs inside it, and goes on without adb.
    func interrupt() {
        let serial = self.serial
        let target = self.target

        Task {
            try? await AndroidSDK.shell(serial: serial, command: "am force-stop \(target)")
        }

        self.process.interrupt()
    }

    func wait() async -> Bool {
        _ = await self.process.wait()

        return self.lock.withLock {
            return self.passed
        }
    }

    var announcesTest: Bool {
        return true
    }

    /// With `-r`, a test starting is reported as status code 1 (0 is a pass, -2 a failure).
    func saysTestBegan(line: String) -> Bool {
        return Self.saysTestBegan(line: line)
    }

    static func saysTestBegan(line: String) -> Bool {
        return line.trimmingCharacters(in: .whitespaces) == "INSTRUMENTATION_STATUS_CODE: 1"
    }

    /// "OK (1 test)", also printed with `-r`, at the end of its result stream. A test that doesn't exist gives
    /// "OK (0 tests)", which isn't a pass.
    static func saysPassed(line: String) -> Bool {
        guard let match = line.firstMatch(of: /^OK \((\d+) tests?\)/) else {
            return false
        }

        return match.1 != "0"
    }

    private func markPassed() {
        self.lock.withLock {
            self.passed = true
        }
    }
}
