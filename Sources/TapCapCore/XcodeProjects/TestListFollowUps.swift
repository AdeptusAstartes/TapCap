//
//  TestListFollowUps.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

/// Decides when a change to a project's files means its tests should be checked again.
///
/// A change that arrives while a list is being made isn't dropped: it's remembered, and the tests
/// are checked again afterwards. But some projects change their own files as they build (a script
/// that writes a version number, say), and each build would then lead to another, forever. So only
/// a few checks may follow each other without a quiet spell; a change after one starts afresh.
public struct TestListFollowUps: Sendable {

    /// How many checks may follow each other without a quiet spell.
    static let limit = 3

    /// How long after a check a change still counts as part of it, in seconds. Longer than the
    /// file watcher takes to report a change.
    static let quietSpell = 3.0

    private var changedWhileListing = false
    private var inARow = 0
    private var lastFinished = Date.distantPast

    public init() {
    }

    /// Files changed. Returns whether to check the tests now; while a list is being made, that
    /// waits for `finished`.
    public mutating func changed(isListing: Bool, at time: Date = Date()) -> Bool {
        if isListing {
            self.changedWhileListing = true
            return false
        }

        if time.timeIntervalSince(self.lastFinished) > Self.quietSpell {
            self.inARow = 0
        }

        return self.follow()
    }

    /// A list was made, or failed. Returns whether files changed meanwhile, so to check again.
    public mutating func finished(at time: Date = Date()) -> Bool {
        self.lastFinished = time

        guard self.changedWhileListing else {
            return false
        }

        self.changedWhileListing = false
        return self.follow()
    }

    private mutating func follow() -> Bool {
        guard self.inARow < Self.limit else {
            return false
        }

        self.inARow += 1
        return true
    }
}
