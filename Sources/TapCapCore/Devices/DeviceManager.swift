//
//  DeviceManager.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

/// Finds the devices that can be recorded. Not a singleton: it keeps no state.
public struct DeviceManager: Sendable {

    public init() {
    }

    /// The devices running right now: simulators, then emulators. Trouble looking for one kind doesn't
    /// hide the other; it's only an error when nothing is found.
    public func runningDevices() async throws -> [any Device] {
        async let simulators = Self.result {
            return try await Simulator.bootedDevices()
        }
        async let emulators = Self.result {
            return try await Emulator.runningDevices()
        }
        let results = await [simulators, emulators]
        let devices = results.flatMap { result in
            return (try? result.get()) ?? []
        }

        if devices.isEmpty {
            for result in results {
                _ = try result.get()
            }
        }

        return devices
    }

    private static func result(find: () async throws -> [any Device]) async -> Result<[any Device], any Error> {
        do {
            return .success(try await find())
        } catch {
            return .failure(error)
        }
    }
}
