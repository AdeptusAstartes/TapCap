//
//  Choosing.swift
//  TapCap
//
//  Created on 12/15/26.
//

import TapCapCore
import Foundation

/// Works out what a command acts on, from its arguments or by asking: which TapCap file, and which
/// device.
enum Choosing {

    /// Whether TapCap can ask the person running it a question.
    static func canAsk(output: Output) -> Bool {
        return output.isForPeople && isatty(STDIN_FILENO) == 1
    }

    /// Which test in a project, and which TapCap file, as given on the command line.
    struct TestOptions {
        var scheme: String?
        var module: String?
        var variant: String?
        var test: String?
        var settings: String?
    }

    /// The TapCap file a command works on: the one named, the one of the project a named flow or test is
    /// in, or the last one used.
    ///
    /// - Parameter create: make the project's TapCap file if it doesn't have one, and remember the test in
    ///   it as the one picked last (`take` and `edit`).
    static func tapCapFile(argument: String?, options: TestOptions = TestOptions(), create: Bool, output: Output) throws -> TapCapFile {
        let file: TapCapFile

        if let argument {
            let url = URL(argument: argument)
            file = TapCapFile.isTapCapFile(url: url) ? try TapCapFile.load(url: url) : try self.projectFile(target: url, options: options, create: create, output: output)
        } else {
            guard let last = TapCapState.load().lastFile else {
                throw CLIError.noLastFile
            }

            file = try TapCapFile.load(url: URL(fileURLWithPath: last))
        }

        for setting in file.unknownSettings {
            output.warn(text: "\(file.url.lastPathComponent) has a setting TapCap doesn't know, \"\(setting)\". It's ignored.")
        }

        return file
    }

    /// Remembers the file for the next bare command.
    static func remember(file: TapCapFile) {
        TapCapState.remember(file: file.url)
    }

    /// The take a command works on: a take folder, or the newest of a project or flow, or of the last one used.
    /// Comes with the TapCap file it was found through, or nil for a take named by its folder.
    static func take(argument: String?, output: Output) throws -> (take: Take, file: TapCapFile?) {
        if let argument {
            let url = URL(argument: argument)
            var isFolder: ObjCBool = false

            if FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder) && isFolder.boolValue {
                return (try Take.load(folder: url), nil)
            }
        }

        let file = try self.tapCapFile(argument: argument, create: false, output: output)

        guard let newest = Take.list(in: file.takesFolderURL).first else {
            throw TakeError.noTakes(file.takesFolderURL)
        }

        return (newest, file)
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

    /// The TapCap file for a flow, Xcode project, or Android project, with the test asked for picked.
    private static func projectFile(target: URL, options: TestOptions, create: Bool, output: Output) throws -> TapCapFile {
        if MaestroWorkspace.isConfig(url: target) {
            throw TapCapFileError.workspaceConfig(target)
        }

        let isProject = TapCapFile.isXcodeProject(url: target) || AndroidProjectManager().isProject(url: target)

        guard isProject || TapCapFile.isFlow(url: target) else {
            throw TapCapFileError.notAFlow(target)
        }

        if !FileManager.default.fileExists(atPath: target.path) {
            throw TapCapFileError.notFound(target)
        }

        let found = try self.existingFile(target: target, options: options)

        // A project named without a test means the one picked last, and a flow's own file runs that flow.
        if let found, found.hasTest, found.workspaceURL == nil || (isProject && options.test == nil) {
            return found
        }

        // Checked before anything is made.
        _ = try self.picking(target: target, options: options, in: found ?? TapCapFile(url: target, settings: TapCapSettings()))

        guard let file = try found ?? self.newFile(target: target, options: options, create: create, output: output) else {
            throw CLIError.noTapCapFile(target)
        }

        let picked = try self.picking(target: target, options: options, in: file)

        if create && picked != file {
            try picked.save()
        }

        return picked
    }

    /// The TapCap file there already is: the one given with --settings, the project's, or a flow's own.
    private static func existingFile(target: URL, options: TestOptions) throws -> TapCapFile? {
        let own = TapCapFile.url(forFlow: target)
        let url = options.settings.map(URL.init(argument:)) ?? ProjectFileManager().file(containing: target) ?? (TapCapFile.isFlow(url: target) ? own : nil)

        guard let url, FileManager.default.fileExists(atPath: url.path) else {
            return nil
        }

        return try TapCapFile.load(url: url)
    }

    private static func newFile(target: URL, options: TestOptions, create: Bool, output: Output) throws -> TapCapFile? {
        guard create else {
            return nil
        }

        let manager = ProjectFileManager()
        var locations = manager.suggestion(for: target)

        if let settings = options.settings {
            locations.settingsFile = URL(argument: settings)

            guard TapCapFile.isTapCapFile(url: locations.settingsFile) else {
                throw CLIError.notATapCapFileName(locations.settingsFile)
            }
        }

        let file = try manager.makeFile(project: target, runner: .maestro, locations: locations)
        output.say(text: "Created \(file.url.path) with the default settings. Takes go in \(file.allTakesFolderURL.path).")
        return file
    }

    /// The file with the flow, or the test named in the options, picked.
    private static func picking(target: URL, options: TestOptions, in file: TapCapFile) throws -> TapCapFile {
        if TapCapFile.isFlow(url: target) {
            return file.picking(flow: target)
        }

        if TapCapFile.isXcodeProject(url: target) {
            guard let scheme = options.scheme, let test = options.test else {
                throw CLIError.needsSchemeAndTest(target)
            }

            return file.picking(test: test, scheme: scheme, project: target)
        }

        guard let module = options.module, let variant = options.variant, let test = options.test else {
            throw CLIError.needsModuleVariantAndTest(target)
        }

        return file.picking(androidTest: test, module: module, variant: variant, project: target)
    }
}
