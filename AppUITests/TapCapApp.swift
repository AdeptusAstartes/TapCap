//
//  TapCapApp.swift
//  TapCap
//
//  Created on 12/17/26.
//

import XCTest

/// Launches the app for a UI test on a home folder of its own, which is deleted when the test ends.
@MainActor
enum TapCapApp {

    /// Launches the app on a home folder of its own. A first launch shows the welcome sheet, with no window
    /// layout saved, as on a Mac that's never run TapCap.
    static func launch(test: XCTestCase, firstLaunch: Bool = false) -> XCUIApplication {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("TapCapUITests-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        Self.copyTestBeds(to: home.appendingPathComponent("Repository"))

        test.addTeardownBlock {
            try? FileManager.default.removeItem(at: home)
        }

        return Self.launch(home: home, test: test, firstLaunch: firstLaunch)
    }

    /// Quits the app and launches it again on the same home folder, as a person reopening it would.
    static func relaunch(app: XCUIApplication, test: XCTestCase) -> XCUIApplication {
        app.terminate()
        return Self.launch(home: URL(fileURLWithPath: app.launchEnvironment["CFFIXED_USER_HOME"] ?? ""), test: test)
    }

    private static func launch(home: URL, test: XCTestCase, firstLaunch: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["CFFIXED_USER_HOME"] = home.path

        // Gradle keeps its downloads in the real home, and they shouldn't be downloaded again for every test.
        if let real = getpwuid(getuid()).map({ record in
            return String(cString: record.pointee.pw_dir)
        }) {
            app.launchEnvironment["GRADLE_USER_HOME"] = real + "/.gradle"

            // The app looks for the Android SDK in its home folder, unless it's told where it is.
            app.launchEnvironment["ANDROID_HOME"] = ProcessInfo.processInfo.environment["ANDROID_HOME"] ?? real + "/Library/Android/sdk"

            // The key debug builds are signed with. With one made for the test's home, an emulator that has the test
            // bed's app from any other build refuses to replace it.
            app.launchEnvironment["ANDROID_USER_HOME"] = ProcessInfo.processInfo.environment["ANDROID_USER_HOME"] ?? real + "/.android"
        }

        // Settings given as arguments win over saved ones. Saved settings are shared by every test in a run
        // (the scheme clears them before it), so a first launch sets aside the window's layout too.
        if firstLaunch {
            app.launchArguments += ["-hasShownWelcome", "NO", "-NSWindow Frame main", "", "-NSSplitView Subview Frames main, SidebarNavigationSplitView", "()"]
        } else {
            app.launchArguments += ["-hasShownWelcome", "YES"]
        }
        app.launch()

        test.addTeardownBlock {
            app.terminate()
        }

        return app
    }

    /// The repository's folder, where the test beds are. The app is given copies of them (`testBeds(app:)`):
    /// opening them where they are, often under ~/Desktop, would ask for access to that folder.
    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()

    /// The copy of the repository's test beds in the app's home: TestBed and TestProjects.
    static func testBeds(app: XCUIApplication) -> URL {
        return Self.home(app: app).appendingPathComponent("Repository")
    }

    /// Copies TestBed and TestProjects, without what their builds leave in them.
    private static func copyTestBeds(to folder: URL) {
        let manager = FileManager.default
        let skipped: Set<String> = ["build", ".gradle", ".kotlin"]

        for name in ["TestBed", "TestProjects"] {
            let source = Self.repository.appendingPathComponent(name)
            let items = manager.enumerator(at: source, includingPropertiesForKeys: [.isDirectoryKey])

            while let item = items?.nextObject() as? URL {
                if skipped.contains(item.lastPathComponent) {
                    items?.skipDescendants()
                    continue
                }

                let relative = String(item.path.dropFirst(source.path.count))
                let destination = folder.appendingPathComponent(name + relative)
                let isFolder = (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true

                if isFolder {
                    try? manager.createDirectory(at: destination, withIntermediateDirectories: true)
                } else {
                    try? manager.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try? manager.copyItem(at: item, to: destination)
                }
            }
        }
    }

    /// Starts a project the way a person does: File ▸ New Project…, typing its path into the panel, and
    /// accepting the setup sheet, with the kind of test chosen if it asks.
    static func open(project: String, kind: String?, app: XCUIApplication) {
        let sheet = Self.startOpening(project: project, app: app)
        XCTAssertTrue(sheet.waitForExistence(timeout: 10), "The setup sheet didn't show")

        if let kind {
            sheet.radioButtons[kind].click()
        }

        Self.create(sheet: sheet, app: app)
    }

    /// Clicks the setup sheet's Create… and saves the project file in the app's home, never beside the test
    /// bed, where the Save panel starts.
    static func create(sheet: XCUIElement, app: XCUIApplication) {
        sheet.buttons["Create…"].click()
        let panel = app.dialogs["save-panel"]
        let create = panel.buttons["OKButton"]
        XCTAssertTrue(create.waitForExistence(timeout: 10), "The Save panel didn't show")
        app.typeKey("g", modifierFlags: [.command, .shift])
        app.typeText(Self.home(app: app).path + "\n")
        create.click()
    }

    /// Starts a project through File ▸ New Project… and returns the setup sheet.
    static func startOpening(project: String, app: XCUIApplication) -> XCUIElement {
        // A path in the test beds, or a full one (a copy in the test's home).
        Self.choose(path: project.hasPrefix("/") ? project : Self.testBeds(app: app).appendingPathComponent(project).path, menuItem: "New Project…", app: app)
        return app.windows.firstMatch.sheets.firstMatch
    }

    /// Opens a TapCap file through File ▸ Open Project…, or starts a project of a single flow through
    /// File ▸ New Project….
    static func openFile(path: String, app: XCUIApplication) {
        let item = path.hasSuffix(".tapcap") ? "Open Project…" : "New Project…"
        Self.choose(path: path.hasPrefix("/") ? path : Self.testBeds(app: app).appendingPathComponent(path).path, menuItem: item, app: app)
    }

    /// Clicks an item in the File menu.
    static func menu(item: String, app: XCUIApplication) {
        let file = app.menuBars.menuBarItems["File"]
        let menuItem = file.menus.menuItems[item]

        // An item can be disabled for a moment while something opens: the menu is opened again until it isn't.
        for _ in 0..<10 {
            file.click()

            if menuItem.isEnabled {
                menuItem.click()
                return
            }

            app.typeKey(.escape, modifierFlags: [])
            Thread.sleep(forTimeInterval: 0.5)
        }

        XCTFail("\(item) stayed disabled")
    }

    /// Opens the Open panel from a File menu item, types a path into it, and opens that. Now and then the
    /// panel doesn't appear, so the menu is tried again.
    static func choose(path: String, menuItem: String, app: XCUIApplication) {
        for _ in 0..<3 {
            Self.menu(item: menuItem, app: app)

            if let panel = Self.openPanel(app: app, timeout: 15) {
                Self.enter(path: path, panel: panel)
                return
            }

            app.typeKey(.escape, modifierFlags: [])
        }

        XCTFail("The Open panel didn't show. The app shows: \(app.debugDescription.prefix(3000))")
    }

    /// Types a path into the Open panel that's showing (opened by a button, like Change…), and opens it.
    static func choose(path: String, app: XCUIApplication) {
        guard let panel = Self.openPanel(app: app, timeout: 15) else {
            XCTFail("The Open panel didn't show. The app shows: \(app.debugDescription.prefix(3000))")
            return
        }

        Self.enter(path: path, panel: panel)
    }

    /// The Open panel: a sheet on the window, a sheet on another sheet (Project Settings' Change… buttons),
    /// or a window of its own.
    private static func openPanel(app: XCUIApplication, timeout: TimeInterval) -> XCUIElement? {
        let onSheet = app.windows.firstMatch.sheets.firstMatch.sheets.firstMatch
        let candidates = [onSheet, app.windows.firstMatch.sheets.firstMatch, app.dialogs.firstMatch]
        let deadline = Date().addingTimeInterval(timeout)

        while Date() < deadline {
            let panel = candidates.first { candidate in
                return candidate.exists && (candidate.buttons["Open"].exists || candidate.buttons["Choose"].exists)
            }

            if let panel {
                return panel
            }

            Thread.sleep(forTimeInterval: 0.2)
        }

        return nil
    }

    private static func enter(path: String, panel: XCUIElement) {
        panel.typeKey("g", modifierFlags: [.command, .shift])
        panel.typeText(path + "\n")
        let open = panel.buttons["Open"]
        (open.exists ? open : panel.buttons["Choose"]).click()
    }

    /// Makes a project from parts of the test beds, copied into the app's home: "maestro" and "ios" from
    /// TestBed make a project with flows and iOS tests, and nothing else.
    static func combine(parts: [String], app: XCUIApplication) throws -> String {
        let project = Self.home(app: app).appendingPathComponent("Projects/\(parts.joined(separator: "-"))")
        try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)

        for part in parts {
            try FileManager.default.copyItem(at: Self.testBeds(app: app).appendingPathComponent("TestBed/\(part)"), to: project.appendingPathComponent(part))
        }

        return project.path
    }

    /// The home folder the app runs on.
    static func home(app: XCUIApplication) -> URL {
        return URL(fileURLWithPath: app.launchEnvironment["CFFIXED_USER_HOME"] ?? "")
    }

    /// Makes a take of a flow, without its videos, where the app looks for the flow's takes.
    /// The take's device ID is unique, so a test can find its own take, in the Trash say.
    @discardableResult
    static func makeTake(flow: String, app: XCUIApplication, id: String = UUID().uuidString) throws -> URL {
        let file = try Self.tapCapFileURL(app: app)
        let takes = try Self.takesFolder(app: app)
        let name = (flow as NSString).deletingPathExtension.replacingOccurrences(of: "/", with: "-")
        let take = takes.appendingPathComponent("\(name)/2026-12-17 10.00.00")
        try FileManager.default.createDirectory(at: take, withIntermediateDirectories: true)

        let record = """
            {
              "tapCapFile": "\(file.path)", "tapCapVersion": "development build",
              "device": { "deviceType": "iPhone", "name": "Test iPhone", "platform": "iOS", "udid": "\(id)" },
              "deviceToolVersion": "27.2", "flow": "\(Self.testBeds(app: app).appendingPathComponent("TestBed/\(flow)").path)", "format": 4,
              "passed": true, "recordingStart": "2026-12-17T15:00:00.000Z", "runner": "maestro", "runnerVersion": "2.14.0",
              "scale": 3, "touches": []
            }
            """
        try record.write(to: take.appendingPathComponent(".take.json"), atomically: true, encoding: .utf8)
        return take
    }

    /// The project's takes folder, as its TapCap file says.
    static func takesFolder(app: XCUIApplication) throws -> URL {
        let file = try Self.tapCapFileURL(app: app)
        let settings = try Self.tapCapFile(app: app)
        // "~" is the app's home, not this test runner's.
        let folder = (settings["takesFolder"] as? String ?? "").replacingOccurrences(of: "~", with: Self.home(app: app).path, options: .anchored)
        return URL(fileURLWithPath: folder, relativeTo: file.deletingLastPathComponent()).standardizedFileURL
    }

    /// Every take in the project's takes folder: the folders with a `.take.json`.
    static func takeFolders(app: XCUIApplication) throws -> [URL] {
        let items = FileManager.default.enumerator(at: try Self.takesFolder(app: app), includingPropertiesForKeys: nil)?.compactMap { item in
            return item as? URL
        } ?? []

        return items.filter { url in
            return url.lastPathComponent == ".take.json"
        }.map { url in
            return url.deletingLastPathComponent()
        }
    }

    /// What the left panel shows, top to bottom: its text and buttons, and for a pop-up menu the choice,
    /// like "Menu: paidDebug". Read in one pass, so it's what was on screen at one moment.
    static func sidebar(app: XCUIApplication) -> [String] {
        return Self.texts(in: Self.sidebarOutline(app: app))
    }

    /// The text, buttons, and pop-up choices in an element, in order, read in one pass.
    static func texts(in element: XCUIElement) -> [String] {
        guard let snapshot = try? element.snapshot() else {
            return []
        }

        var lines: [String] = []
        Self.collect(snapshot: snapshot, into: &lines)
        return lines
    }

    private static func collect(snapshot: any XCUIElementSnapshot, into lines: inout [String]) {
        switch snapshot.elementType {
        // A pop-up menu's name is an empty text beside it.
        case .staticText, .button:
            if !snapshot.label.isEmpty {
                lines.append(snapshot.label)
            }

        case .popUpButton:
            lines.append("Menu: \(snapshot.value as? String ?? "")")

        // A disclosure triangle reports the whole list again inside it.
        case .disclosureTriangle:
            return

        default:
            for child in snapshot.children {
                Self.collect(snapshot: child, into: &lines)
            }
        }
    }

    /// Waits until the left panel has a row with this text, for lists that take a build or Gradle.
    static func waitForSidebar(row: String, app: XCUIApplication, timeout: TimeInterval) -> Bool {
        let outline = Self.sidebarOutline(app: app)
        return outline.buttons[row].waitForExistence(timeout: timeout) || outline.staticTexts[row].exists
    }

    /// Waits until one of the left panel's pop-up menus shows this choice: the build variants come from
    /// Gradle, after the tests.
    static func waitForSidebarMenu(showing choice: String, app: XCUIApplication, timeout: TimeInterval) -> Bool {
        return Self.sidebarOutline(app: app).popUpButtons.matching(NSPredicate(format: "value == %@", choice)).firstMatch.waitForExistence(timeout: timeout)
    }

    /// Chooses an item in the left panel's pop-up menu that shows another choice now.
    static func choose(item: String, inMenuShowing current: String, app: XCUIApplication) {
        let popUp = Self.sidebarOutline(app: app).popUpButtons.matching(NSPredicate(format: "value == %@", current)).firstMatch
        popUp.click()
        popUp.menuItems[item].click()
    }

    /// The open project's TapCap file, as the app saved it.
    static func tapCapFile(app: XCUIApplication) throws -> [String: Any] {
        return try Self.json(url: try Self.tapCapFileURL(app: app))
    }

    /// Where the app says it is, in what it remembers in its home folder. Not found by looking for one: the test beds
    /// may have project files of their own.
    static func tapCapFileURL(app: XCUIApplication) throws -> URL {
        let state = try Self.json(url: Self.home(app: app).appendingPathComponent("Library/Application Support/TapCap/state.json"))
        return URL(fileURLWithPath: try XCTUnwrap(state["lastFile"] as? String, "The app has no project open"))
    }

    private static func json(url: URL) throws -> [String: Any] {
        return try XCTUnwrap(JSONSerialization.jsonObject(with: try Data(contentsOf: url)) as? [String: Any])
    }

    /// The flow Record Take would record, by its file's name: the left panel shows takes only once a test is
    /// picked, and the settings file says which.
    static func pickedFlow(app: XCUIApplication) -> String? {
        guard Self.sidebarOutline(app: app).staticTexts["Takes"].waitForExistence(timeout: 10) else {
            return nil
        }

        return ((try? Self.tapCapFile(app: app))?["flow"] as? String).map { flow in
            return URL(fileURLWithPath: flow).lastPathComponent
        }
    }

    /// The row of a take in the left panel, found by its touches and device.
    static func takeRow(touches: String, app: XCUIApplication) -> XCUIElement {
        return Self.sidebarOutline(app: app).descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", touches)).firstMatch
    }

    /// Picks a flow or test in the left panel, and waits until it's picked: its takes are listed. A click
    /// while the list is still being redrawn can be lost, so it's clicked again.
    static func pick(row: String, app: XCUIApplication) {
        let takes = Self.sidebarOutline(app: app).staticTexts["Takes"]

        for _ in 0..<3 {
            Self.sidebarOutline(app: app).buttons[row].click()

            if takes.waitForExistence(timeout: 5) {
                return
            }
        }

        XCTFail("\(row) wasn't picked. The left panel shows: \(Self.sidebar(app: app))")
    }

    static func sidebarOutline(app: XCUIApplication) -> XCUIElement {
        return app.windows.firstMatch.outlines["Sidebar"]
    }
}
