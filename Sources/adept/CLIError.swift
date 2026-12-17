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
