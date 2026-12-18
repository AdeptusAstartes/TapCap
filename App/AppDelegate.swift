//
//  AppDelegate.swift
//  Adept
//
//  Created on 12/17/26.
//

import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {

    /// What has to finish before Adept quits (putting a device's status bar back). Set by the app.
    var quitting: (@MainActor () async -> Void)?

    // No window tabs, so View has no Show Tab Bar or Show All Tabs.
    func applicationWillFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return true
    }

    // Quits once `quitting` is done; it only waits on the device's own tool, a moment.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let quitting = self.quitting else {
            return .terminateNow
        }

        self.quitting = nil

        Task { @MainActor in
            await quitting()
            sender.reply(toApplicationShouldTerminate: true)
        }

        return .terminateLater
    }
}
