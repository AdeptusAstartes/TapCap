//
//  CLIError.swift
//  Adept
//
//  Created on 12/17/26.
//

import AdeptCore
import Foundation

enum CLIError: Error, CustomStringConvertible {
    case noLastFile
    case noAdeptFile(URL)
    case notAnAdeptFileName(URL)
    case noDevice([DevicePlatform])
    case manyDevices([any Device])
    case unknownDevice(String, [DevicePlatform])
    case leftover(String)
    case needsSchemeAndTest(URL)
    case needsModuleVariantAndTest(URL)

    var description: String {
        switch self {
        case .noLastFile:
            return "No Adept file has been used yet. Run a flow with: adept take path/to/flow.yaml"

        case .noAdeptFile(let project):
            return "\(project.lastPathComponent) has no Adept file yet. \"adept take\" creates one."

        case .notAnAdeptFileName(let url):
            return "\(url.lastPathComponent) can't be an Adept file: its name has to end in \(AdeptFile.fileExtension)."

        case .noDevice(let platforms):
            return "No \(DevicePlatform.deviceKinds(of: platforms)) is running. Start one, then try again."

        case .manyDevices(let devices):
            let list = devices.map { device in
                return "  \(device.name) (\(device.id))"
            }.joined(separator: "\n")
            return "More than one device is running. Pick one with --device:\n\(list)"

        case .unknownDevice(let id, let platforms):
            return "No running \(DevicePlatform.deviceKinds(of: platforms)) has the ID \(id)."

        case .needsSchemeAndTest(let url):
            return "To run a UI test in \(url.lastPathComponent), give --scheme and --test (like AppUITests/PreviewTests/testPreview). `adept tests \(url.lastPathComponent) --scheme <scheme>` lists them."

        case .needsModuleVariantAndTest(let url):
            return "To run an Android test in \(url.lastPathComponent), give --module, --variant and --test (like :app, debug and com.example.app.JourneyTest#journey). `adept tests \(url.lastPathComponent)` lists them."

        case .leftover(let problem):
            return "\(problem) Stop it and try again."
        }
    }
}
