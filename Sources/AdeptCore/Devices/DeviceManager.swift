//
//  DeviceManager.swift
//  Adept
//
//  Created on 12/17/26.
//

import Foundation

/// Finds the devices that can be recorded. Not a singleton: it keeps no state.
public struct DeviceManager: Sendable {

    public init() {
    }

    /// The devices running right now.
    public func runningDevices() async throws -> [any Device] {
        return try await Simulator.bootedDevices()
    }
}
