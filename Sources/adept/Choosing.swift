//
//  Choosing.swift
//  Adept
//
//  Created on 12/15/26.
//

import AdeptCore
import Foundation

enum CLIError: Error, CustomStringConvertible {
    case noLastFile
    case noAdeptFile(URL)
    case noSimulator
    case manySimulators([SimulatorDevice])
    case unknownDevice(String)
    case leftover(String)
    case needsSchemeAndTest(URL)

    var description: String {
        switch self {
        case .noLastFile:
            return "No Adept file has been used yet. Run a flow with: adept take path/to/flow.yaml"

        case .noAdeptFile(let flow):
            return "\(flow.lastPathComponent) has no Adept file yet. \"adept take\" or \"adept edit\" with the flow creates \(AdeptFile.url(forFlow: flow).lastPathComponent)."

        case .noSimulator:
            return "No iOS Simulator is booted. Boot one in Xcode or Simulator, then try again."

        case .manySimulators(let devices):
            let list = devices.map { device in
                return "  \(device.name) (\(device.udid))"
            }.joined(separator: "\n")
            return "More than one simulator is booted. Pick one with --device:\n\(list)"

        case .unknownDevice(let udid):
            return "No booted simulator has the UDID \(udid)."

        case .needsSchemeAndTest(let url):
            return "To run a UI test in \(url.lastPathComponent), give --scheme and --test (like AppUITests/PreviewTests/testPreview). `adept tests \(url.lastPathComponent) --scheme <scheme>` lists them."

        case .leftover(let problem):
            return "\(problem) Stop it and try again."
        }
    }
}

enum Choosing {

    /// Whether Adept can ask the person running it a question.
    static func canAsk(output: Output) -> Bool {
        return !output.json && isatty(STDIN_FILENO) == 1
    }

    /// The Adept file a command works on: the one named (an Adept file, or a flow whose Adept
    /// file sits beside it), or the last one used.
    ///
    /// - Parameter create: make the flow's Adept file if it doesn't exist (`take` and `edit`).
    static func adeptFile(argument: String?, scheme: String? = nil, test: String? = nil, create: Bool, output: Output) throws -> AdeptFile {
        let file: AdeptFile

        if let argument {
            let url = URL(fileURLWithPath: NSString(string: argument).expandingTildeInPath).standardizedFileURL

            if AdeptFile.isAdeptFile(url: url) {
                file = try AdeptFile.load(url: url)
            } else if MaestroWorkspace.isConfig(url: url) {
                throw AdeptFileError.workspaceConfig(url)
            } else if AdeptFile.isFlow(url: url) {
                file = try self.adeptFile(flow: url, create: create, output: output)
            } else if AdeptFile.isXcodeProject(url: url) {
                guard let scheme, let test else {
                    throw CLIError.needsSchemeAndTest(url)
                }

                file = try self.adeptFile(new: AdeptFile.makeNew(project: url, scheme: scheme, test: test), create: create, output: output)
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

    /// The simulator to record: the one named with `--device`, the only one booted, or one the
    /// person picks. With `--json` or no terminal, more than one booted is an error.
    static func device(udid: String?, output: Output) async throws -> SimulatorDevice {
        let devices = try await Simulator.bootedDevices()

        if let udid {
            guard let device = devices.first(where: { device in
                return device.udid == udid
            }) else {
                throw CLIError.unknownDevice(udid)
            }

            return device
        }

        guard let first = devices.first else {
            throw CLIError.noSimulator
        }

        if devices.count == 1 {
            return first
        }

        if !self.canAsk(output: output) {
            if output.json {
                output.emit(event: JSONEvent(event: "devices", devices: devices))
            }

            throw CLIError.manySimulators(devices)
        }

        output.say(text: "More than one simulator is booted:")

        for (index, device) in devices.enumerated() {
            output.say(text: "  \(index + 1). \(device.name) (\(device.udid))")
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

        if FileManager.default.fileExists(atPath: url.path) {
            return try AdeptFile.load(url: url)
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
