//
//  AppDelegate.swift
//  Adept
//
//  Created on 12/17/26.
//

import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {

    // No window tabs, so View has no Show Tab Bar or Show All Tabs.
    func applicationWillFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return true
    }
}
