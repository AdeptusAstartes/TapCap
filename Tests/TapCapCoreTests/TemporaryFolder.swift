//
//  TemporaryFolder.swift
//  TapCap
//
//  Created on 12/31/26.
//

import Foundation

/// Where a test keeps its files. A suite holds one as a property: each test gets its own, and everything in it is
/// deleted when the test ends, passed or failed.
final class TemporaryFolder: Sendable {
    private let url = FileManager.default.temporaryDirectory.appendingPathComponent("tapcap-tests-\(UUID().uuidString)").standardizedFileURL

    deinit {
        try? FileManager.default.removeItem(at: self.url)
    }

    /// A new, empty folder.
    func makeFolder() throws -> URL {
        let folder = self.url.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }
}
