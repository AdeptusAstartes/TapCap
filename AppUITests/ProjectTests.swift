//
//  ProjectTests.swift
//  Adept
//
//  Created on 12/17/26.
//

import XCTest

/// Opening projects, their settings and their takes, in the real app, on the test beds. None of these needs
/// a simulator or emulator.
@MainActor
final class ProjectTests: XCTestCase {

    /// TestBed has three kinds of test, so it asks which; android-variants has one, so it doesn't.
    func testOnlyAProjectWithSeveralKindsAsksWhichToRecord() throws {
        let app = AdeptApp.launch(test: self)
        let sheet = AdeptApp.startOpening(project: "TestBed", app: app)
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        let kinds = sheet.radioButtons.allElementsBoundByIndex.map { button in
            return button.label
        }
        XCTAssertEqual(kinds, ["Maestro flows", "iOS UI tests", "Android UI tests"])
        sheet.buttons["Cancel"].click()

        let other = AdeptApp.startOpening(project: "TestProjects/android-variants", app: app)
        XCTAssertTrue(other.waitForExistence(timeout: 10))
        XCTAssertEqual(other.radioButtons.count, 0)
    }

    func testCancellingTheSetupOpensNothing() throws {
        let app = AdeptApp.launch(test: self)
        let sheet = AdeptApp.startOpening(project: "TestBed", app: app)
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        sheet.buttons["Cancel"].click()

        XCTAssertTrue(AdeptApp.sidebar(app: app).isEmpty)
        XCTAssertTrue(app.windows.firstMatch.splitGroups.firstMatch.buttons["Open Project…"].waitForExistence(timeout: 5))
        XCTAssertFalse(AdeptApp.sidebarOutline(app: app).staticTexts["Takes"].exists)
    }

    /// Opening a project again doesn't ask again, and the flow picked last is still picked.
    func testAProjectReopensWithItsPickedFlow() throws {
        let app = AdeptApp.launch(test: self)
        AdeptApp.open(project: "TestBed", kind: "Maestro flows", app: app)
        XCTAssertTrue(AdeptApp.waitForSidebar(row: "like.yaml", app: app, timeout: 10))
        AdeptApp.sidebarOutline(app: app).buttons["like.yaml"].click()
        AdeptApp.menu(item: "Close Project", app: app)

        let sheet = AdeptApp.startOpening(project: "TestBed", app: app)
        XCTAssertTrue(AdeptApp.waitForSidebar(row: "like.yaml", app: app, timeout: 10))
        XCTAssertFalse(sheet.exists, "It asked again")
        XCTAssertEqual(AdeptApp.pickedFlow(app: app), "like.yaml")
    }

    /// Quitting and opening the app again brings back the project and the flow that were open.
    func testRelaunchingReopensWhatWasOpen() throws {
        var app = AdeptApp.launch(test: self)
        AdeptApp.open(project: "TestBed", kind: "Maestro flows", app: app)
        XCTAssertTrue(AdeptApp.waitForSidebar(row: "scroll.yaml", app: app, timeout: 10))
        AdeptApp.sidebarOutline(app: app).buttons["scroll.yaml"].click()

        app = AdeptApp.relaunch(app: app, test: self)
        XCTAssertTrue(AdeptApp.waitForSidebar(row: "scroll.yaml", app: app, timeout: 10))
        XCTAssertEqual(AdeptApp.pickedFlow(app: app), "scroll.yaml")
    }

    /// Project Settings changes the kind of test, and the left panel follows.
    func testChangingTheKindChangesTheList() throws {
        let app = AdeptApp.launch(test: self)
        AdeptApp.open(project: "TestBed", kind: "Maestro flows", app: app)
        XCTAssertTrue(AdeptApp.waitForSidebar(row: "like.yaml", app: app, timeout: 10))

        AdeptApp.menu(item: "Project Settings…", app: app)
        let sheet = app.windows.firstMatch.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))
        sheet.radioButtons["Android UI tests"].click()
        sheet.buttons["Save"].click()

        XCTAssertTrue(AdeptApp.waitForSidebar(row: "JourneyTest/journey", app: app, timeout: 300))
        XCTAssertFalse(AdeptApp.sidebar(app: app).contains("like.yaml"))
        XCTAssertEqual(try AdeptApp.adeptFile(app: app)["runner"] as? String, "instrumented")
    }

    /// Moving the takes folder asks about the takes in the old one; Move takes them along.
    func testMovingTheTakesFolderMovesTheTakes() throws {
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
        XCTAssertTrue(self.waitFor(path: moved.path, exists: true))
        XCTAssertFalse(FileManager.default.fileExists(atPath: take.path))
    }

    /// "Leave Them" keeps the takes where they were.
    func testLeavingTheTakesBehind() throws {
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
        sheet.buttons.matching(identifier: "Change…").element(boundBy: 1).click()
        AdeptApp.choose(path: newFolder.path, app: app)
        sheet.buttons["Save"].click()

        let leave = app.buttons["Leave Them"]
        XCTAssertTrue(leave.waitForExistence(timeout: 5))
        leave.click()

        XCTAssertTrue(FileManager.default.fileExists(atPath: take.path))
        let settings = try AdeptApp.adeptFile(app: app)
        XCTAssertEqual(URL(fileURLWithPath: settings["takesFolder"] as? String ?? "").lastPathComponent, "New Takes")
    }

    /// Close Project goes back to the start screen, which lists the project to open again.
    func testClosingAndReopeningFromRecentProjects() throws {
        let app = AdeptApp.launch(test: self)
        AdeptApp.open(project: "TestBed", kind: "Maestro flows", app: app)
        XCTAssertTrue(AdeptApp.waitForSidebar(row: "like.yaml", app: app, timeout: 10))

        AdeptApp.menu(item: "Close Project", app: app)
        let content = app.windows.firstMatch.splitGroups.firstMatch
        XCTAssertTrue(content.buttons["Open Project…"].waitForExistence(timeout: 5))
        XCTAssertTrue(AdeptApp.sidebar(app: app).isEmpty)

        let recent = content.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "TestBed")).firstMatch
        XCTAssertTrue(recent.waitForExistence(timeout: 5), "TestBed isn't in Recent Projects")
        recent.click()
        XCTAssertTrue(AdeptApp.waitForSidebar(row: "like.yaml", app: app, timeout: 10))
    }

    /// A single flow opens by itself, without a project around it.
    func testOpeningASingleFlow() throws {
        let app = AdeptApp.launch(test: self)
        AdeptApp.openFile(path: "TestBed/maestro/like.yaml", app: app)

        let sheet = app.windows.firstMatch.sheets.firstMatch
        if sheet.waitForExistence(timeout: 5) {
            sheet.buttons["Create"].click()
        }

        XCTAssertTrue(app.buttons["Record Take"].waitForExistence(timeout: 10))
        XCTAssertEqual(AdeptApp.pickedFlow(app: app), "like.yaml")
        XCTAssertFalse(AdeptApp.sidebar(app: app).contains("scroll.yaml"))
        XCTAssertTrue((try AdeptApp.adeptFile(app: app)["flow"] as? String ?? "").hasSuffix("like.yaml"))
    }

    /// The style is the project's: changed with one flow, it's saved, and it's the other flows' too.
    func testTheStyleIsSavedForTheWholeProject() throws {
        let app = AdeptApp.launch(test: self)
        AdeptApp.open(project: "TestBed", kind: "Maestro flows", app: app)
        XCTAssertTrue(AdeptApp.waitForSidebar(row: "like.yaml", app: app, timeout: 10))
        AdeptApp.sidebarOutline(app: app).buttons["like.yaml"].click()

        // The style menu has no name of its own; it shows the style, Ring to start with.
        let style = app.windows.firstMatch.popUpButtons.matching(NSPredicate(format: "value == %@", "Ring")).firstMatch
        XCTAssertTrue(style.waitForExistence(timeout: 5))
        style.click()
        style.menuItems["Fire"].click()
        AdeptApp.sidebarOutline(app: app).buttons["scroll.yaml"].click()

        let fire = app.windows.firstMatch.popUpButtons.matching(NSPredicate(format: "value == %@", "Fire")).firstMatch
        XCTAssertTrue(fire.waitForExistence(timeout: 5), "The style isn't Fire with scroll.yaml")
        let saved = try AdeptApp.adeptFile(app: app)["style"] as? [String: Any]
        XCTAssertEqual(saved?["indicator"] as? String, "fire")
    }

    /// Each flow has its own takes, listed only with it.
    func testTakesAreListedUnderTheirOwnFlow() throws {
        let app = AdeptApp.launch(test: self)
        AdeptApp.open(project: "TestBed", kind: "Maestro flows", app: app)
        XCTAssertTrue(AdeptApp.waitForSidebar(row: "like.yaml", app: app, timeout: 10))
        AdeptApp.sidebarOutline(app: app).buttons["like.yaml"].click()
        try AdeptApp.makeTake(flow: "maestro/like.yaml", app: app)

        AdeptApp.sidebarOutline(app: app).buttons["scroll.yaml"].click()
        XCTAssertTrue(AdeptApp.waitForSidebar(row: "No takes yet. Click Record Take.", app: app, timeout: 5))

        AdeptApp.sidebarOutline(app: app).buttons["like.yaml"].click()
        XCTAssertTrue(AdeptApp.takeRow(touches: "0 touches · Test iPhone", app: app).waitForExistence(timeout: 10), "\(AdeptApp.sidebar(app: app))")
        XCTAssertFalse(AdeptApp.sidebar(app: app).contains("No takes yet. Click Record Take."))
    }

    /// Move to Trash takes a take out of the list and off the disk.
    func testDeletingATake() throws {
        let app = AdeptApp.launch(test: self)
        AdeptApp.open(project: "TestBed", kind: "Maestro flows", app: app)
        XCTAssertTrue(AdeptApp.waitForSidebar(row: "like.yaml", app: app, timeout: 10))
        AdeptApp.sidebarOutline(app: app).buttons["like.yaml"].click()
        let take = try AdeptApp.makeTake(flow: "maestro/like.yaml", app: app)
        AdeptApp.sidebarOutline(app: app).buttons["scroll.yaml"].click()
        AdeptApp.sidebarOutline(app: app).buttons["like.yaml"].click()

        let row = AdeptApp.takeRow(touches: "0 touches · Test iPhone", app: app)
        XCTAssertTrue(row.waitForExistence(timeout: 10), "\(AdeptApp.sidebar(app: app))")
        row.rightClick()
        app.menuItems["Move to Trash"].click()

        XCTAssertTrue(AdeptApp.waitForSidebar(row: "No takes yet. Click Record Take.", app: app, timeout: 10))
        XCTAssertFalse(FileManager.default.fileExists(atPath: take.path))
    }

    private func waitFor(path: String, exists: Bool) -> Bool {
        for _ in 0..<50 {
            if FileManager.default.fileExists(atPath: path) == exists {
                return true
            }

            Thread.sleep(forTimeInterval: 0.1)
        }

        return false
    }
}
