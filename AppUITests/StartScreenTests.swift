//
//  StartScreenTests.swift
//  Adept
//
//  Created on 12/17/26.
//

import XCTest

/// The start screen, shown while nothing is open.
@MainActor
final class StartScreenTests: XCTestCase {

    func testOpenProjectShowsTheOpenPanel() throws {
        let app = AdeptApp.launch(test: self)
        let button = app.windows.firstMatch.splitGroups.firstMatch.buttons["Open Project…"]
        XCTAssertTrue(button.waitForExistence(timeout: 10))

        button.click()
        let panel = app.sheets.firstMatch.exists ? app.sheets.firstMatch : app.dialogs.firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 5))
        panel.buttons["Cancel"].click()
        XCTAssertTrue(button.waitForExistence(timeout: 5))
    }

    /// With nothing open, there's nothing to close or change.
    func testTheFileMenuWithNothingOpen() throws {
        let app = AdeptApp.launch(test: self)
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10))

        app.menuBars.menuBarItems["File"].click()
        let menu = app.menuBars.menuBarItems["File"].menus.firstMatch
        XCTAssertTrue(menu.menuItems["Open Project…"].isEnabled)
        XCTAssertFalse(menu.menuItems["Project Settings…"].isEnabled)
        menu.typeKey(.escape, modifierFlags: [])
    }
}
