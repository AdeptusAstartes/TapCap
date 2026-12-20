//
//  WiringTests.swift
//  TapCap
//
//  Created on 12/18/26.
//

import AVFoundation
import XCTest

/// That the window is wired to the app: what's found, chosen and recorded is checked by the fast tests
/// (AppTests) and the take tests (Tests/DeviceTests); these check that the menus, panels, sheets and
/// buttons reach it. They take the Mac's mouse and keyboard for about two minutes.
@MainActor
final class WiringTests: XCTestCase {

    /// A first launch, as on a Mac that's never run TapCap: the welcome sheet, then the start screen, and a new
    /// project on a test bed gets as far as its flows. A crash at first launch once got past every other test.
    func testFirstLaunch() throws {
        let app = TapCapApp.launch(test: self, firstLaunch: true)
        let welcome = app.windows.firstMatch.sheets.firstMatch
        XCTAssertTrue(welcome.buttons["Get Started"].waitForExistence(timeout: 15), "The welcome sheet didn't show")
        welcome.buttons["Get Started"].click()

        XCTAssertTrue(app.windows.firstMatch.buttons["New Project…"].waitForExistence(timeout: 10), "The start screen didn't show")
        TapCapApp.open(project: "TestBed/maestro", kind: nil, app: app)
        XCTAssertTrue(TapCapApp.waitForSidebar(row: "like.yaml", app: app, timeout: 15), "\(TapCapApp.sidebar(app: app))")
    }

    /// File ▸ New Project…, the Open panel and the setup sheet start a project, and picking a flow in the
    /// left panel picks it.
    func testOpeningAProjectAndPickingAFlow() throws {
        let app = TapCapApp.launch(test: self)
        let sheet = TapCapApp.startOpening(project: "TestBed", app: app)
        XCTAssertTrue(sheet.waitForExistence(timeout: 10), "The setup sheet didn't show")
        XCTAssertEqual(sheet.radioButtons.count, 3, "TestBed has three kinds of test to choose from")
        sheet.radioButtons["Maestro flows"].click()
        TapCapApp.create(sheet: sheet, app: app)

        XCTAssertTrue(TapCapApp.waitForSidebar(row: "like.yaml", app: app, timeout: 10), "\(TapCapApp.sidebar(app: app))")
        TapCapApp.sidebarOutline(app: app).buttons["like.yaml"].click()
        XCTAssertEqual(TapCapApp.pickedFlow(app: app), "like.yaml")
    }

    /// Record Take runs the test, the take appears in the list, selected, and it's made at the outputs checked
    /// in the toolbar too. Recording works the same for every runner, so one is enough here: Espresso on an
    /// emulator, the quickest. Skipped with no emulator running.
    func testRecordingATake() async throws {
        let app = TapCapApp.launch(test: self)
        TapCapApp.open(project: "TestBed/android", kind: nil, app: app)
        XCTAssertTrue(TapCapApp.waitForSidebar(row: "EspressoTest/gestures", app: app, timeout: 300))
        TapCapApp.pick(row: "EspressoTest/gestures", app: app)

        // The device menu offers only emulators for an Android test, and is titled with the one chosen.
        let picker = app.windows.firstMatch.menuButtons["Device"]
        XCTAssertTrue(picker.waitForExistence(timeout: 30))
        let emulator = picker.label.isEmpty ? picker.title : picker.label
        try XCTSkipIf(emulator.isEmpty || emulator.hasPrefix("No "), "Start an emulator to record on")

        // Square, and App Store Preview, which Android takes skip with a warning. 16:9 stays off. The project
        // is in this launch's own home, so the choice doesn't outlive the test.
        app.windows.firstMatch.buttons["Outputs"].click()
        let square = app.checkBoxes["Output square"]
        XCTAssertTrue(square.waitForExistence(timeout: 10), "The Outputs popover didn't open")

        for checkBox in [square, app.checkBoxes["Output appStorePreview"]] {
            // The box itself, beside the first line: a click in the middle lands on its long description.
            checkBox.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0)).withOffset(CGVector(dx: 8, dy: 9)).click()
            XCTAssertEqual(checkBox.value as? Int, 1, "\(checkBox.identifier) didn't turn on")
        }

        app.typeKey(.escape, modifierFlags: [])
        XCTAssertEqual(try TapCapApp.tapCapFile(app: app)["outputs"] as? [String], ["appStorePreview", "square"])
        XCTAssertEqual(app.windows.firstMatch.buttons["Outputs"].value as? String, "Outputs: Original + 2 more")

        let record = app.windows.firstMatch.buttons["Record Take"]
        XCTAssertTrue(record.isEnabled, "Record Take is disabled. The window shows: \(TapCapApp.texts(in: app.windows.firstMatch))")
        record.click()
        let stop = app.windows.firstMatch.buttons["Stop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 30), "The take didn't start: \(TapCapApp.texts(in: app.windows.firstMatch))")
        await self.fulfillment(of: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: stop)], timeout: 600)
        XCTAssertFalse(stop.exists, "The take didn't end in 10 minutes")

        let row = TapCapApp.takeRow(touches: "3 touches · \(emulator)", app: app)
        XCTAssertTrue(row.waitForExistence(timeout: 10), "No take with 3 touches. The window shows: \(TapCapApp.texts(in: app.windows.firstMatch))")
        let selected = TapCapApp.sidebarOutline(app: app).outlineRows.containing(NSPredicate(format: "label == %@", row.label)).firstMatch
        XCTAssertTrue(selected.isSelected, "The new take isn't selected")

        // The take's videos: the original and Square, and nothing for App Store Preview or 16:9.
        let warning = app.windows.firstMatch.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@",
                                                                                                    "No App Store Preview was made", "No App Store Preview was made")).firstMatch
        XCTAssertTrue(warning.waitForExistence(timeout: 10), "No warning that App Store Preview was skipped: \(TapCapApp.texts(in: app.windows.firstMatch))")
        let take = try XCTUnwrap(try TapCapApp.takeFolders(app: app).first)
        let folders = try FileManager.default.contentsOfDirectory(atPath: take.path).filter { name in
            return !name.hasPrefix(".")
        }
        XCTAssertEqual(Set(folders), ["Original", "Square"])

        for folder in ["Original", "Square"] {
            let videos = try FileManager.default.contentsOfDirectory(atPath: take.appendingPathComponent(folder).path)
            XCTAssertEqual(Set(videos), ["recording.mov", "touch-overlay.mov", "combined.mp4"], folder)
        }

        let tracks = try await AVURLAsset(url: take.appendingPathComponent("Square/combined.mp4")).loadTracks(withMediaType: .video)
        let track = try XCTUnwrap(tracks.first)
        let size = try await track.load(.naturalSize)
        XCTAssertEqual(size, CGSize(width: 1080, height: 1080))
    }

    /// File ▸ Project Settings…, its Change… button, the Open panel and the question about the takes move
    /// them.
    func testMovingTheTakesFolder() throws {
        let app = TapCapApp.launch(test: self)
        TapCapApp.open(project: "TestBed", kind: "Maestro flows", app: app)
        XCTAssertTrue(TapCapApp.waitForSidebar(row: "like.yaml", app: app, timeout: 10))
        TapCapApp.sidebarOutline(app: app).buttons["like.yaml"].click()
        let take = try TapCapApp.makeTake(flow: "maestro/like.yaml", app: app)
        let newFolder = TapCapApp.home(app: app).appendingPathComponent("New Takes")
        try FileManager.default.createDirectory(at: newFolder, withIntermediateDirectories: true)

        TapCapApp.menu(item: "Project Settings…", app: app)
        let sheet = app.windows.firstMatch.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))

        // The second Change… is the takes folder's.
        sheet.buttons.matching(identifier: "Change…").element(boundBy: 1).click()
        TapCapApp.choose(path: newFolder.path, app: app)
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
