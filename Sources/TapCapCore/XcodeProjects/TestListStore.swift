//
//  TestListStore.swift
//  TapCap
//
//  Created on 12/17/26.
//

import CryptoKit
import Foundation

/// A scheme's tests as last listed, with the fingerprint of the files that decide them (see
/// `UITestInputs`), so the list is only built again when one of them changes. Or, when listing them
/// failed, why, so the same failure isn't built over and over.
public struct TestListRecord: Codable, Equatable, Sendable {

    /// Raised when lists are made differently, so older ones are listed again rather than trusted.
    /// 2: a scheme's skipped tests are left out (format 1 had none and included them).
    static let currentFormat = 2

    public var project: String
    public var scheme: String
    public var tests: [String]

    /// The fingerprint of the files that decide the tests. For a failure, the stamp of the
    /// project's whole folder: the mistake can be anywhere in what's built, app code included.
    public var fingerprint: String

    /// Each input file's size, date, and hash, by path, so the next check only reads changed files.
    public var hashes: [String: FileHash]
    public var listed: Date

    /// Why the tests couldn't be listed; nil if they were.
    public var failure: String?

    /// How the list was made; see `currentFormat`.
    public var format: Int?
}

/// Saved test lists, one file per project and scheme in `~/Library/Caches/TapCap/TestLists/`:
/// TapCap's own data, never written into the user's project. They can always be built again, so
/// they're caches; losing one costs one build.
public enum TestListStore {

    static var folder: URL {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return caches.appendingPathComponent("TapCap/TestLists")
    }

    public static func load(project: URL, scheme: String) -> TestListRecord? {
        guard let data = try? Data(contentsOf: Self.url(project: project, scheme: scheme)) else {
            return nil
        }

        guard let record = try? JSONDecoder().decode(TestListRecord.self, from: data), record.format == TestListRecord.currentFormat else {
            return nil
        }

        return record
    }

    public static func save(record: TestListRecord) {
        let url = Self.url(project: URL(fileURLWithPath: record.project), scheme: record.scheme)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)

        if let data = try? JSONEncoder().encode(record) {
            try? data.write(to: url, options: .atomic)
        }
    }

    /// A file named for the project's path and the scheme, hashed (paths are long and full of slashes).
    private static func url(project: URL, scheme: String) -> URL {
        let key = project.standardizedFileURL.path + "\n" + scheme
        let name = SHA256.hash(data: Data(key.utf8)).prefix(16).map { byte in
            return String(format: "%02x", byte)
        }.joined()
        return Self.folder.appendingPathComponent(name + ".json")
    }
}
