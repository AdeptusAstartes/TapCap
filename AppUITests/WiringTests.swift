//
//  WiringTests.swift
//  Adept
//
//  Created on 12/18/26.
//

import XCTest

/// That the window is wired to the app: what's found, chosen and recorded is checked by the fast tests
/// (AppTests) and the take tests (Tests/DeviceTests); these check that the menus, panels, sheets and
/// buttons reach it. They take the Mac's mouse and keyboard for about two minutes.
@MainActor
final class WiringTests: XCTestCase {

    /// File ▸ Open Project…, the Open panel and the setup sheet open a project, and picking a flow in the
    /// left panel picks it.
    func testOpeningAProjectAndPickingAFlow() throws {
        let app = AdeptApp.launch(test: self)
        let sheet = AdeptApp.startOpening(project: "TestBed", app: app)
        XCTAssertTrue(sheet.waitForExistence(timeout: 10), "The setup sheet didn't show")
        XCTAssertEqual(sheet.radioButtons.count, 3, "TestBed has three kinds of test to choose from")
        sheet.radioButtons["Maestro flows"].click()
        sheet.buttons["Create"].click()

        XCTAssertTrue(AdeptApp.waitForSidebar(row: "like.yaml", app: app, timeout: 10), "\(AdeptApp.sidebar(app: app))")
        AdeptApp.sidebarOutline(app: app).buttons["like.yaml"].click()
        XCTAssertEqual(AdeptApp.pickedFlow(app: app), "like.yaml")
    }

    /// Record Take runs the test and the take appears in the list, selected. Recording works the same for
    /// every runner, so one is enough here: Espresso on an emulator, the quickest. Skipped with no
    /// emulator running.
    func testRecordingATake() throws {
        let app = AdeptApp.launch(test: self)
        AdeptApp.open(project: "TestBed/android", kind: nil, app: app)
        XCTAssertTrue(AdeptApp.waitForSidebar(row: "EspressoTest/gestures", app: app, timeout: 300))
        AdeptApp.sidebarOutline(app: app).buttons["EspressoTest/gestures"].click()

        // The menu offers only emulators for an Android test.
        let picker = app.windows.firstMatch.popUpButtons["Device"]
        XCTAssertTrue(picker.waitForExistence(timeout: 30))
        let emulator = picker.value as? String ?? ""
        try XCTSkipIf(emulator.isEmpty || emulator.hasPrefix("No "), "Start an emulator to record on")

        app.windows.firstMatch.buttons["Record Take"].click()
        let stop = app.windows.firstMatch.buttons["Stop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 30), "The take didn't start: \(AdeptApp.texts(in: app.windows.firstMatch))")
        let ended = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: stop)], timeout: 600)
        XCTAssertEqual(ended, .completed, "The take didn't end in 10 minutes")

        let row = AdeptApp.takeRow(touches: "3 touches · \(emulator)", app: app)
        XCTAssertTrue(row.waitForExistence(timeout: 10), "No take with 3 touches. The window shows: \(AdeptApp.texts(in: app.windows.firstMatch))")
        let selected = AdeptApp.sidebarOutline(app: app).outlineRows.containing(NSPredicate(format: "label == %@", row.label)).firstMatch
        XCTAssertTrue(selected.isSelected, "The new take isn't selected")
    }

    /// File ▸ Project Settings…, its Change… button, the Open panel and the question about the takes move
    /// them.
    func testMovingTheTakesFolder() throws {
        let app = AdeptApp.launch(test: self)
        AdeptApp.open(project: "TestBed", kind: "Maestro flows", app: app)
        XCTAssertTrue(AdeptApp.waitForSidebar(row: "like.yaml", app: app, timeout: 10))
        AdeptApp.sidebarOutline(app: app).buttons["like.yaml"].click()
        let take = try AdeptApp.makeTake(flow: "maestro/like.yaml", app: app)
        let newFolder = AdeptApp.home(app: app).appendingPathComponent("New Takes")
        try FileManager.default.createDirectory(at: newFolder, withIntermediateDirectories: true)

        AdeptApp.menu(item: "Project Settings…", app: app)
        let sheet = app.windows.firstMatch.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))

        // The second Change… is the takes folder's.
        sheet.buttons.matching(identifier: "Change…").element(boundBy: 1).click()
        AdeptApp.choose(path: newFolder.path, app: app)
        sheet.buttons["Save"].click()

        let move = app.buttons["Move"]
        XCTAssertTrue(move.waitForExistence(timeout: 5), "It didn't ask about the take")
        move.click()

        let moved = newFolder.appendingPathComponent("maestro-like/\(take.lastPathComponent)/.take.json")
        let arrived = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            return FileManager.default.fileExists(atPath: moved.path)
        }, object: nil)], timeout: 5)
        XCTAssertEqual(arrived, .completed, "The take didn't move")
        XCTAssertFalse(FileManager.default.fileExists(atPath: take.path))
    }
}
