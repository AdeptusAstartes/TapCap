//
//  GitRepository.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

/// The Git repository a file is in, for telling what's shared with a team from what's only on this Mac.
enum GitRepository {

    /// The repository's top folder, or nil for something that isn't in one.
    static func root(containing url: URL) -> URL? {
        var folder = url.standardizedFileURL

        while folder.path != "/" {
            if FileManager.default.fileExists(atPath: folder.appendingPathComponent(".git").path) {
                return folder
            }

            folder = folder.deletingLastPathComponent().standardizedFileURL
        }

        return nil
    }
}
