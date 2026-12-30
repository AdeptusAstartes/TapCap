//
//  FallbackTouchSource.swift
//  TapCap
//
//  Created on 12/16/26.
//

import Foundation

/// A Maestro take's touches on a simulator: from backboardd's log (every touch the simulator gets, with its real path),
/// with Maestro's driver log as the backup when that can't start or reads nothing (an Xcode whose log wording
/// TapCap doesn't know yet). Both watch during the take, but only the one in use is shown live.
///
/// It isn't the recap log, which has only the touches made through XCTest: a flow's scripts can have other tools make
/// some, such as the simulator-server that comes with Maestro.
public final class FallbackTouchSource: TouchSource, @unchecked Sendable {
    private let main: BackBoardTouchSource
    private let backup: MaestroLogSource
    private let lock = NSLock()
    private var mainFailure: String?

    /// - Parameter display: the simulator's screen, for the backup's swipes in landscape. Nil if it isn't known.
    public init(udid: String, display: DeviceDisplay?) {
        self.main = BackBoardTouchSource(udid: udid)
        self.backup = MaestroLogSource(udid: udid, display: display)
    }

    public func prepare() async throws {
        do {
            try await self.main.prepare()
        } catch {
            self.keep(failure: String(describing: error))
        }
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
            reading.warnings.append("Couldn't read the simulator's touch log (\(failure)), so touches come from Maestro's driver log.")
            return reading
        }

        let mainReading = await self.main.finish(recordingStart: recordingStart, duration: duration, scale: scale)

        if mainReading.touches.isEmpty && !backupReading.touches.isEmpty {
            var reading = backupReading
            reading.warnings.append("The simulator's touch log had no touches, so they come from Maestro's driver log. TapCap may not know this Xcode's log wording yet.")
            return reading
        }

        return mainReading
    }

    public func stop() {
        self.main.stop()
    }

    private func keep(failure: String) {
        self.lock.withLock {
            self.mainFailure = failure
        }
    }

    private func failure() -> String? {
        return self.lock.withLock {
            return self.mainFailure
        }
    }
}
