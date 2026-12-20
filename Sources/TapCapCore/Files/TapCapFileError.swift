//
//  TapCapFileError.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

public enum TapCapFileError: Error, CustomStringConvertible {
    case unreadable(URL, String)
    case badSetting(URL, String, String)
    case newerFormat(URL, Int)
    case nothingPicked(URL)
    case missingFlow(URL, String)
    case missingProject(URL, String)
    case notAFlow(URL)
    case noAppID(URL)
    case notFound(URL)
    case workspaceConfig(URL)

    public var description: String {
        switch self {
        case .unreadable(let url, let detail):
            return "\(url.path) isn't valid JSON: \(detail)"

        case .badSetting(let url, let setting, let detail):
            return "\(url.path): the setting \"\(setting)\" \(detail)"

        case .newerFormat(let url, let version):
            return "\(url.path) is format \(version), from a newer TapCap. Update TapCap to use it."

        case .nothingPicked(let url):
            return "\(url.path) doesn't say what to run yet. Pick one of the project's flows or tests."

        case .missingFlow(let url, let flow):
            return "\(url.path): the flow \"\(flow)\" doesn't exist. A path in \"flow\" that doesn't start with / is relative to the TapCap file."

        case .missingProject(let url, let project):
            return "\(url.path): the project \"\(project)\" doesn't exist. A path in \"project\" that doesn't start with / is relative to the TapCap file."

        case .notAFlow(let url):
            return "\(url.path) isn't a flow (.yaml or .yml), an Xcode project or workspace, an Android project's folder (with gradlew), or a project file (.tapcap)."

        case .noAppID(let url):
            return "\(url.lastPathComponent) isn't a Maestro flow: it has no appId (or url) line above its steps, which Maestro needs."

        case .notFound(let url):
            return "\(url.path) doesn't exist."

        case .workspaceConfig(let url):
            return "\(url.lastPathComponent) is the Maestro workspace's settings, not a flow. Pick one of the workspace's flows (a .yaml file with the steps to run), or the workspace folder."
        }
    }
}
