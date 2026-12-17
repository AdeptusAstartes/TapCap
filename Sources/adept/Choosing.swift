//
//  Choosing.swift
//  Adept
//
//  Created on 12/15/26.
//

import AdeptCore
import Foundation

/// Works out what a command acts on, from its arguments or by asking: which Adept file, and which
/// device.
enum Choosing {

    /// Whether Adept can ask the person running it a question.
    static func canAsk(output: Output) -> Bool {
        return !output.json && isatty(STDIN_FILENO) == 1
    }

    /// Which test in a project, as given on the command line.
    struct TestOptions {
        var scheme: String?
        var module: String?
        var variant: String?
        var test: String?
    }

    /// The Adept file a command works on: the one named (an Adept file, or a flow or test that has
    /// one), or the last one used.
    ///
    /// - Parameter create: make the flow's or test's Adept file if it doesn't exist (`take` and `edit`).
    static func adeptFile(argument: String?, options: TestOptions = TestOptions(), create: Bool, output: Output) throws -> AdeptFile {
        let file: AdeptFile

        if let argument {
            let url = URL(argument: argument)

            if AdeptFile.isAdeptFile(url: url) {
                file = try AdeptFile.load(url: url)
            } else if MaestroWorkspace.isConfig(url: url) {
                throw AdeptFileError.workspaceConfig(url)
            } else if AdeptFile.isFlow(url: url) {
                file = try self.adeptFile(flow: url, create: create, output: output)
            } else if AdeptFile.isXcodeProject(url: url) {
                guard let scheme = options.scheme, let test = options.test else {
                    throw CLIError.needsSchemeAndTest(url)
                }

                file = try self.adeptFile(new: AdeptFile.makeNew(project: url, scheme: scheme, test: test), create: create, output: output)
            } else if AndroidProjectManager().isProject(url: url) {
                guard let module = options.module, let variant = options.variant, let test = options.test else {
                    throw CLIError.needsModuleVariantAndTest(url)
                }

                file = try self.adeptFile(new: AdeptFile.makeNew(gradleProject: url, module: module, variant: variant, test: test), create: create, output: output)
            } else {
                throw AdeptFileError.notAFlow(url)
            }
        } else {
            guard let last = AdeptState.load().lastFile else {
                throw CLIError.noLastFile
            }

            file = try AdeptFile.load(url: URL(fileURLWithPath: last))
        }

        for setting in file.unknownSettings {
            output.warn(text: "\(file.url.lastPathComponent) has a setting Adept doesn't know, \"\(setting)\". It's ignored.")
        }

        return file
    }

    /// Remembers the file for the next bare command.
    static func remember(file: AdeptFile) {
        AdeptState.remember(file: file.url)
    }

    /// The device to use: the one named with `--device`, the only one running, or one the person
    /// picks. Only devices of these platforms count. With `--json` or no terminal, more than one
    /// running is an error.
    static func device(id: String?, platforms: [DevicePlatform], output: Output) async throws -> any Device {
        let devices = try await DeviceManager().runningDevices().filter { device in
            return platforms.contains(device.platform)
        }

        if let id {
            guard let device = devices.first(where: { device in
                return device.id == id
            }) else {
                throw CLIError.unknownDevice(id, platforms)
            }

            return device
        }

        guard let first = devices.first else {
            throw CLIError.noDevice(platforms)
        }

        if devices.count == 1 {
            return first
        }

        if !self.canAsk(output: output) {
            throw CLIError.manyDevices(devices)
        }

        output.say(text: "More than one device is running:")

        for (index, device) in devices.enumerated() {
            output.say(text: "  \(index + 1). \(device.name) (\(device.id))")
        }

        while true {
            print("Record which one? [1-\(devices.count)] ", terminator: "")
            fflush(stdout)

            guard let answer = readLine() else {
                throw ReportedError()
            }

            if let number = Int(answer.trimmingCharacters(in: .whitespaces)), number >= 1 && number <= devices.count {
                return devices[number - 1]
            }
        }
    }

    /// A yes-or-no question; no is the default.
    static func confirm(question: String) -> Bool {
        print("\(question) [y/N] ", terminator: "")
        fflush(stdout)
        let answer = readLine()?.trimmingCharacters(in: .whitespaces).lowercased() ?? ""
        return answer == "y" || answer == "yes"
    }

    /// The flow's Adept file, made (with every setting at its default) if it's missing and
    /// `create` is set. An unwritable folder gets a warning, and the defaults are used.
    private static func adeptFile(flow: URL, create: Bool, output: Output) throws -> AdeptFile {
        let url = AdeptFile.url(forFlow: flow)

        if FileManager.default.fileExists(atPath: url.path) {
            return try AdeptFile.load(url: url)
        }

        if !FileManager.default.fileExists(atPath: flow.path) {
            throw AdeptFileError.notFound(flow)
        }

        guard create else {
            throw CLIError.noAdeptFile(flow)
        }

        return try self.adeptFile(new: AdeptFile.makeNew(flow: flow), create: create, output: output)
    }

    /// The Adept file at a new file's place if there is one; otherwise the new file, saved.
    private static func adeptFile(new file: AdeptFile, create: Bool, output: Output) throws -> AdeptFile {
        let url = file.url

        if let existing = try file.existing() {
            return existing
        }

        guard create else {
            throw CLIError.noAdeptFile(url)
        }

        do {
            try file.save()
            output.say(text: "Created \(url.path) with the default settings.")
        } catch {
            output.warn(text: "Couldn't create \(url.path) (\(error.localizedDescription)), so this take uses the default settings.")
        }

        return file
    }
}
