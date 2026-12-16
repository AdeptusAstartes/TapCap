//
//  SimulatorScreen.swift
//  Adept
//
//  Created on 12/15/26.
//

import CoreVideo
import Foundation
import IOSurface
import ObjectiveC

public enum SimulatorScreenError: Error, CustomStringConvertible {
    case frameworkMissing(String)
    case unsupported(String)
    case deviceNotFound(String)
    case noScreen(String)

    public var description: String {
        switch self {
        case .frameworkMissing(let path):
            return "Couldn't load \(path), so the simulator can't be shown live."

        case .unsupported(let what):
            return "This Xcode's simulator doesn't work the way Adept expects (\(what)), so the simulator can't be shown live. Adept has been tested with Xcode \(AdeptVersion.testedXcodeVersions.joined(separator: ", "))."

        case .deviceNotFound(let udid):
            return "No simulator has the UDID \(udid)."

        case .noScreen(let name):
            return "\(name) has no screen to show. Is it booted?"
        }
    }
}

/// A live view of a booted simulator's screen, read straight from CoreSimulator, the way
/// Simulator.app does: full resolution, every frame, and no Screen Recording permission.
///
/// CoreSimulator is a private Apple framework, so this can break with any Xcode release.
/// Everything that depends on it is in this file, and it fails with an error rather than
/// guessing. Tested with Xcode 27.2.
public final class SimulatorScreen: @unchecked Sendable {
    private static let frameworkPath = "/Library/Developer/PrivateFrameworks/CoreSimulator.framework/CoreSimulator"

    /// How many frames the simulator has drawn since this connected, to tell when it changes.
    public var framesDrawn: Int {
        self.lock.lock()

        defer {
            self.lock.unlock()
        }

        return self.frameCount
    }

    /// The screen's size in pixels.
    public var size: CGSize {
        self.lock.lock()

        defer {
            self.lock.unlock()
        }

        guard let frame = self.frame else {
            return .zero
        }

        return CGSize(width: CVPixelBufferGetWidth(frame), height: CVPixelBufferGetHeight(frame))
    }

    private let screen: NSObject
    private let callbackID = NSUUID()
    private let queue = DispatchQueue(label: "Adept.SimulatorScreen")
    private let lock = NSLock()

    // The screen's framebuffer, wrapped for Metal and CoreVideo. It updates in place; it's
    // replaced when the simulator swaps to a new surface (a rotation, say).
    private var frame: CVPixelBuffer?
    private var surfaceID: IOSurfaceID = 0
    private var frameCount = 0

    /// Connects to a booted simulator's main screen.
    public init(udid: String) async throws {
        try Self.loadFramework()
        let developerFolder = await Self.developerFolder()
        let device = try Self.device(udid: udid, developerFolder: developerFolder)
        self.screen = try Self.mainScreen(of: device)
        self.refreshSurface()

        guard self.frame != nil else {
            throw SimulatorScreenError.noScreen(String(describing: device.value(forKey: "name") ?? udid))
        }

        self.registerCallbacks()
    }

    deinit {
        self.stop()
    }

    /// The screen as it is now: a BGRA frame that stays current as the simulator draws.
    public func currentFrame() -> CVPixelBuffer? {
        self.lock.lock()

        defer {
            self.lock.unlock()
        }

        return self.frame
    }

    /// Stops listening to the simulator.
    public func stop() {
        _ = self.screen.perform(NSSelectorFromString("unregisterScreenCallbacksWithUUID:"), with: self.callbackID)
    }

    // MARK: - Private
    private static func loadFramework() throws {
        guard dlopen(self.frameworkPath, RTLD_NOW) != nil else {
            throw SimulatorScreenError.frameworkMissing(self.frameworkPath)
        }
    }

    /// The Xcode in use (`xcode-select -p`), whose simulator service to talk to.
    private static func developerFolder() async -> String {
        if let folder = ProcessInfo.processInfo.environment["DEVELOPER_DIR"], !folder.isEmpty {
            return folder
        }

        let output = try? await Shell.run(executable: "/usr/bin/xcode-select", arguments: ["-p"])
        let folder = output?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return folder.isEmpty ? "/Applications/Xcode.app/Contents/Developer" : folder
    }

    /// `SimServiceContext` → its default device set → the device with this UDID.
    private static func device(udid: String, developerFolder: String) throws -> NSObject {
        guard let contextClass = NSClassFromString("SimServiceContext") else {
            throw SimulatorScreenError.unsupported("no SimServiceContext")
        }

        typealias ContextFunction = @convention(c) (AnyClass, Selector, NSString, UnsafeMutablePointer<NSError?>?) -> NSObject?
        typealias DeviceSetFunction = @convention(c) (NSObject, Selector, UnsafeMutablePointer<NSError?>?) -> NSObject?

        let contextSelector = NSSelectorFromString("sharedServiceContextForDeveloperDir:error:")

        guard let contextMethod = class_getClassMethod(contextClass, contextSelector) else {
            throw SimulatorScreenError.unsupported("no sharedServiceContextForDeveloperDir:error:")
        }

        var error: NSError?
        let makeContext = unsafeBitCast(method_getImplementation(contextMethod), to: ContextFunction.self)

        guard let context = makeContext(contextClass, contextSelector, developerFolder as NSString, &error) else {
            throw SimulatorScreenError.unsupported("no service context: \(error?.localizedDescription ?? "unknown error")")
        }

        let deviceSetSelector = NSSelectorFromString("defaultDeviceSetWithError:")

        guard context.responds(to: deviceSetSelector),
              let deviceSetImplementation = class_getMethodImplementation(object_getClass(context), deviceSetSelector) else {
            throw SimulatorScreenError.unsupported("no defaultDeviceSetWithError:")
        }

        let makeDeviceSet = unsafeBitCast(deviceSetImplementation, to: DeviceSetFunction.self)

        guard let deviceSet = makeDeviceSet(context, deviceSetSelector, &error),
              let devices = deviceSet.value(forKey: "devices") as? [NSObject] else {
            throw SimulatorScreenError.unsupported("no device set: \(error?.localizedDescription ?? "unknown error")")
        }

        let match = devices.first { device in
            return (device.value(forKey: "UDID") as? NSUUID)?.uuidString == udid
        }

        guard let match else {
            throw SimulatorScreenError.deviceNotFound(udid)
        }

        return match
    }

    /// The device's I/O ports include one per screen; the main screen is the one with a
    /// framebuffer. Ports are remote proxies, so their methods are called directly (they don't
    /// answer key-value coding).
    private static func mainScreen(of device: NSObject) throws -> NSObject {
        guard let io = device.value(forKey: "io") as? NSObject,
              io.responds(to: NSSelectorFromString("ioPorts")),
              let ports = io.perform(NSSelectorFromString("ioPorts"))?.takeUnretainedValue() as? [NSObject] else {
            throw SimulatorScreenError.unsupported("no I/O ports")
        }

        guard let renderable = NSProtocolFromString("SimDisplayIOSurfaceRenderable"),
              let screenProtocol = NSProtocolFromString("SimScreen") else {
            throw SimulatorScreenError.unsupported("no SimDisplayIOSurfaceRenderable or SimScreen")
        }

        for port in ports {
            guard let descriptor = port.perform(NSSelectorFromString("descriptor"))?.takeUnretainedValue() as? NSObject,
                  descriptor.conforms(to: renderable),
                  descriptor.conforms(to: screenProtocol) else {
                continue
            }

            if descriptor.perform(NSSelectorFromString("framebufferSurface"))?.takeUnretainedValue() is IOSurface {
                return descriptor
            }
        }

        throw SimulatorScreenError.noScreen(String(describing: device.value(forKey: "name") ?? "The simulator"))
    }

    /// Fetches the screen's current surface and wraps it, if it's a different one.
    private func refreshSurface() {
        guard let surface = self.screen.perform(NSSelectorFromString("framebufferSurface"))?.takeUnretainedValue() as? IOSurface else {
            return
        }

        let surfaceID = IOSurfaceGetID(surface)

        self.lock.lock()
        let isNew = surfaceID != self.surfaceID || self.frame == nil
        self.lock.unlock()

        guard isNew else {
            return
        }

        var buffer: Unmanaged<CVPixelBuffer>?
        let attributes = [kCVPixelBufferMetalCompatibilityKey: true] as CFDictionary
        CVPixelBufferCreateWithIOSurface(nil, surface, attributes, &buffer)

        guard let frame = buffer?.takeRetainedValue() else {
            return
        }

        self.lock.lock()
        self.frame = frame
        self.surfaceID = surfaceID
        self.lock.unlock()
    }

    /// Frame and surface-change callbacks. Their arguments aren't needed, so the blocks take none.
    private func registerCallbacks() {
        typealias RegisterFunction = @convention(c) (NSObject, Selector, NSUUID, DispatchQueue, AnyObject, AnyObject, AnyObject) -> Void

        let selector = NSSelectorFromString("registerScreenCallbacksWithUUID:callbackQueue:frameCallback:surfacesChangedCallback:propertiesChangedCallback:")

        guard self.screen.responds(to: selector), let implementation = class_getMethodImplementation(object_getClass(self.screen), selector) else {
            return
        }

        let frameDrawn: @convention(block) () -> Void = { [weak self] in
            guard let self else {
                return
            }

            self.lock.lock()
            self.frameCount += 1
            self.lock.unlock()
        }

        let surfacesChanged: @convention(block) () -> Void = { [weak self] in
            self?.refreshSurface()
        }

        let propertiesChanged: @convention(block) () -> Void = {
        }

        let register = unsafeBitCast(implementation, to: RegisterFunction.self)
        register(self.screen, selector, self.callbackID, self.queue, frameDrawn as AnyObject, surfacesChanged as AnyObject, propertiesChanged as AnyObject)
    }
}
