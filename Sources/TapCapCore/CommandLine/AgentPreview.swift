//
//  AgentPreview.swift
//  TapCap
//
//  Created on 12/23/26.
//

import Foundation

/// An AI agent asking the app to show a project's take in its Preview, after changing the style. The MCP server
/// leaves the project file's path in the folder the app watches for `AgentWork`, and the app takes it from there.
public enum AgentPreview {

    private static var url: URL {
        return AgentWork.folder.appending(path: "preview")
    }

    public static func ask(file: URL) throws {
        try FileManager.default.createDirectory(at: AgentWork.folder, withIntermediateDirectories: true)
        try Data(file.path.utf8).write(to: self.url, options: .atomic)
    }

    /// The project file to preview, or nil if nothing was asked. Each request is given once.
    public static func next() -> URL? {
        guard let path = try? String(contentsOf: self.url, encoding: .utf8) else {
            return nil
        }

        try? FileManager.default.removeItem(at: self.url)
        return URL(filePath: path)
    }
}
