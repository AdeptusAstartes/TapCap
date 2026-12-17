//
//  FallbackTouchSource.swift
//  Adept
//
//  Created on 12/16/26.
//

import Foundation

/// A main touch source with a backup: the backup's touches are used when the main source can't
/// start or reads nothing (an Xcode whose log wording Adept doesn't know yet). Both watch during
/// the take, but only the one in use is shown live.
public final class FallbackTouchSource: TouchSource, @unchecked Sendable {
    public let main: any TouchSource
    public let backup: any TouchSource

    /// For warnings: "the simulator's touch log", "Maestro's driver log".
    private let mainName: String
    private let backupName: String
    private let lock = NSLock()
    private var mainFailure: String?

    public init(main: any TouchSource, mainName: String, backup: any TouchSource, backupName: String) {
        self.main = main
        self.mainName = mainName
        self.backup = backup
        self.backupName = backupName
    }

    public func prepare() async throws {
        do {
            try await self.main.prepare()
        } catch {
            self.keep(failure: String(describing: error))
        }

        try await self.backup.prepare()
    }

    public func watch(recordingStart: Date, scale: Double, touch: @escaping @Sendable (Int, Touch) -> Void) async {
        let usingBackup = self.failure() != nil

        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                await self.main.watch(recordingStart: recordingStart, scale: scale) { id, found in
                    if !usingBackup {
                        touch(id, found)
                    }
                }
            }

            group.addTask {
                await self.backup.watch(recordingStart: recordingStart, scale: scale) { id, found in
                    if usingBackup {
                        touch(id, found)
                    }
                }
            }
        }
    }

    public func finish(recordingStart: Date, duration: Double, scale: Double) async -> TouchReading {
        let backupReading = await self.backup.finish(recordingStart: recordingStart, duration: duration, scale: scale)

        if let failure = self.failure() {
            var reading = backupReading
            reading.warnings.append("Couldn't read \(self.mainName) (\(failure)), so touches come from \(self.backupName).")
            return reading
        }

        let mainReading = await self.main.finish(recordingStart: recordingStart, duration: duration, scale: scale)

        if mainReading.touches.isEmpty && !backupReading.touches.isEmpty {
            var reading = backupReading
            reading.warnings.append("\(self.mainName.prefix(1).uppercased() + self.mainName.dropFirst()) had no touches, so they come from \(self.backupName). Adept may not know this Xcode's log wording yet.")
            return reading
        }

        return mainReading
    }

    public func stop() {
        self.main.stop()
        self.backup.stop()
    }

    private func keep(failure: String) {
        self.lock.lock()
        self.mainFailure = failure
        self.lock.unlock()
    }

    private func failure() -> String? {
        self.lock.lock()

        defer {
            self.lock.unlock()
        }

        return self.mainFailure
    }
}
