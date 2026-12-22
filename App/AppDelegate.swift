//
//  AppDelegate.swift
//  TapCap
//
//  Created on 12/17/26.
//

import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {

    /// What has to finish before TapCap quits (putting a device's status bar back). Set by the app.
    var quitting: (@MainActor () async -> Void)?

    /// Opens the project file or presets the Finder hands over (a double-click on .tapcap or .tapcappreset files).
    /// Set by the app once its window is up; files that arrive before that wait for it.
    var opening: (@MainActor ([URL]) -> Void)? {
        didSet {
            self.openWaitingFiles()
        }
    }

    private var waitingFiles: [URL] = []

    // No window tabs, so View has no Show Tab Bar or Show All Tabs.
    func applicationWillFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
    }

    // Files opened together stay together, as what happens depends on all of them (`AppViewModel.opened`).
    func application(_ application: NSApplication, open urls: [URL]) {
        self.waitingFiles += urls
        self.openWaitingFiles()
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

    private func openWaitingFiles() {
        guard let opening = self.opening else {
            return
        }

        let files = self.waitingFiles
        self.waitingFiles = []

        if files.isEmpty {
            return
        }

        MainActor.assumeIsolated {
            opening(files)
        }
    }
}
