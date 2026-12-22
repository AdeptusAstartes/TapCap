//
//  CLIError.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import Foundation

enum CLIError: Error, CustomStringConvertible {
    case noLastFile
    case noTapCapFile(URL)
    case notATapCapFileName(URL)
    case noDevice([DevicePlatform])
    case manyDevices([any Device])
    case unknownDevice(String, [DevicePlatform])
    case leftover(String)
    case needsSchemeAndTest(URL)
    case needsModuleVariantAndTest(URL)
    case unknownOutput(String)
    case noVideo(URL)

    var description: String {
        switch self {
        case .noLastFile:
            return "No TapCap file has been used yet. Run a flow with: tapcap take path/to/flow.yaml"

        case .noTapCapFile(let project):
            return "\(project.lastPathComponent) has no TapCap file yet. \"tapcap take\" creates one."

        case .notATapCapFileName(let url):
            return "\(url.lastPathComponent) can't be a TapCap file: its name has to end in \(TapCapFile.fileExtension)."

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
            return "To run a UI test in \(url.lastPathComponent), give --scheme and --test (like AppUITests/PreviewTests/testPreview). `tapcap tests \(url.lastPathComponent) --scheme <scheme>` lists them."

        case .needsModuleVariantAndTest(let url):
            return "To run an Android test in \(url.lastPathComponent), give --module, --variant and --test (like :app, debug and com.example.app.JourneyTest#journey). `tapcap tests \(url.lastPathComponent)` lists them."

        case .unknownOutput(let name):
            return "There's no output \"\(name)\". The outputs: \(VideoOutput.allCases.map(\.rawValue).joined(separator: ", "))."

        case .noVideo(let url):
            return "There's no video at \(url.path). Render the take first."

        case .leftover(let problem):
            return "\(problem) Stop it and try again."
        }
    }
}
