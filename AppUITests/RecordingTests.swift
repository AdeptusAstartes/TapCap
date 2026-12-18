//
//  RecordingTests.swift
//  Adept
//
//  Created on 12/17/26.
//

import XCTest

/// Recording takes from the real app, on a simulator and an emulator that are already running, with the
/// test bed's apps installed (`Scripts/test-takes.sh` installs them). Skipped unless the devices are named:
///
///     TEST_RUNNER_ADEPT_TEST_SIMULATOR="iPhone 18 Pro Max" TEST_RUNNER_ADEPT_TEST_EMULATOR=Pixel_10_Pro_GAPI \
///         xcodebuild -project Adept.xcodeproj -scheme Adept test -only-testing:AdeptUITests/RecordingTests
@MainActor
final class RecordingTests: XCTestCase {
    private let simulator = ProcessInfo.processInfo.environment["ADEPT_TEST_SIMULATOR"] ?? ""
    private let emulator = ProcessInfo.processInfo.environment["ADEPT_TEST_EMULATOR"] ?? ""

    override func setUp() async throws {
        try XCTSkipIf(self.simulator.isEmpty || self.emulator.isEmpty, "Name a simulator and an emulator to record on")
    }

    /// like.yaml taps the heart twice.
    func testRecordingAFlowOnTheSimulator() throws {
        let app = AdeptApp.launch(test: self)
        AdeptApp.open(project: "TestBed", kind: "Maestro flows", app: app)
        XCTAssertTrue(AdeptApp.waitForSidebar(row: "like.yaml", app: app, timeout: 10))
        AdeptApp.sidebarOutline(app: app).buttons["like.yaml"].click()

        self.record(device: self.simulator, app: app)
        let row = AdeptApp.takeRow(touches: "2 touches · \(self.simulator)", app: app)
        XCTAssertTrue(row.waitForExistence(timeout: 180), "No take with 2 touches: \(AdeptApp.sidebar(app: app))")
        XCTAssertTrue(self.isSelected(row: row, app: app), "The new take isn't selected")
    }

    /// The Espresso test taps, swipes and long-presses.
    func testRecordingAnEspressoTestOnTheEmulator() throws {
        let app = AdeptApp.launch(test: self)
        AdeptApp.open(project: "TestBed", kind: "Android UI tests", app: app)
        XCTAssertTrue(AdeptApp.waitForSidebar(row: "EspressoTest/gestures", app: app, timeout: 300))
        AdeptApp.sidebarOutline(app: app).buttons["EspressoTest/gestures"].click()

        self.record(device: self.emulator, app: app)
        let row = AdeptApp.takeRow(touches: "3 touches · \(self.emulator)", app: app)
        XCTAssertTrue(row.waitForExistence(timeout: 300), "No take with 3 touches: \(AdeptApp.sidebar(app: app))")
        XCTAssertTrue(self.isSelected(row: row, app: app), "The new take isn't selected")
    }

    /// A bug we had: a take's warnings never showed. Compose's test tools make no touches Android sees,
    /// and the take says so.
    func testAComposeTakeShowsItsWarning() throws {
        let app = AdeptApp.launch(test: self)
        AdeptApp.open(project: "TestBed", kind: "Android UI tests", app: app)
        XCTAssertTrue(AdeptApp.waitForSidebar(row: "ComposeJourneyTest/journey", app: app, timeout: 300))
        AdeptApp.sidebarOutline(app: app).buttons["ComposeJourneyTest/journey"].click()

        self.record(device: self.emulator, app: app)
        XCTAssertTrue(AdeptApp.takeRow(touches: "0 touches · \(self.emulator)", app: app).waitForExistence(timeout: 300),
                      "The take didn't end: \(AdeptApp.sidebar(app: app))")

        let warning = app.windows.firstMatch.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Android saw no touches")).firstMatch
        XCTAssertTrue(warning.waitForExistence(timeout: 10), "The warning didn't show. The window shows: \(AdeptApp.texts(in: app.windows.firstMatch))")
    }

    /// Stopping partway keeps what was recorded, and the next take can start.
    func testStoppingATakePartway() throws {
        let app = AdeptApp.launch(test: self)
        AdeptApp.open(project: "TestBed", kind: "Maestro flows", app: app)
        XCTAssertTrue(AdeptApp.waitForSidebar(row: "journey.yaml", app: app, timeout: 10))
        AdeptApp.sidebarOutline(app: app).buttons["journey.yaml"].click()

        self.record(device: self.simulator, app: app)
        let stop = app.windows.firstMatch.buttons["Stop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 60))

        // Long enough for the flow to have made some touches.
        Thread.sleep(forTimeInterval: 20)
        stop.click()

        XCTAssertTrue(AdeptApp.takeRow(touches: "touches · \(self.simulator)", app: app).waitForExistence(timeout: 120), "The take wasn't kept")
        XCTAssertTrue(app.windows.firstMatch.buttons["Record Take"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.windows.firstMatch.buttons["Record Take"].isEnabled)
    }

    /// An iOS test can only be recorded on a simulator, and an Android test only on an emulator.
    func testOnlyDevicesThatCanRunTheTestAreOffered() throws {
        let app = AdeptApp.launch(test: self)
        AdeptApp.open(project: "TestBed", kind: "iOS UI tests", app: app)
        XCTAssertTrue(AdeptApp.waitForSidebar(row: "JourneyUITests/testJourney", app: app, timeout: 300))
        AdeptApp.sidebarOutline(app: app).buttons["JourneyUITests/testJourney"].click()
        var devices = self.offeredDevices(app: app)
        XCTAssertTrue(devices.contains(self.simulator), "Offered: \(devices)")
        XCTAssertFalse(devices.contains(self.emulator), "Offered: \(devices)")

        AdeptApp.menu(item: "Project Settings…", app: app)
        let sheet = app.windows.firstMatch.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))
        sheet.radioButtons["Android UI tests"].click()
        sheet.buttons["Save"].click()
        XCTAssertTrue(AdeptApp.waitForSidebar(row: "EspressoTest/gestures", app: app, timeout: 300))
        AdeptApp.sidebarOutline(app: app).buttons["EspressoTest/gestures"].click()

        devices = self.offeredDevices(app: app)
        XCTAssertTrue(devices.contains(self.emulator), "Offered: \(devices)")
        XCTAssertFalse(devices.contains(self.simulator), "Offered: \(devices)")
    }

    // MARK: - Helpers
    /// Chooses the device and clicks Record Take.
    private func record(device: String, app: XCUIApplication) {
        let picker = self.devicePicker(app: app)
        XCTAssertTrue(picker.waitForExistence(timeout: 30))
        picker.click()
        picker.menuItems[device].click()
        XCTAssertEqual(picker.value as? String, device)

        app.windows.firstMatch.buttons["Record Take"].click()
    }

    /// The devices the picker offers.
    private func offeredDevices(app: XCUIApplication) -> [String] {
        let picker = self.devicePicker(app: app)
        XCTAssertTrue(picker.waitForExistence(timeout: 30))
        picker.click()
        let names = picker.menuItems.allElementsBoundByIndex.map { item in
            return item.title
        }
        picker.typeKey(.escape, modifierFlags: [])
        return names
    }

    private func devicePicker(app: XCUIApplication) -> XCUIElement {
        return app.windows.firstMatch.popUpButtons["Device"]
    }

    private func isSelected(row: XCUIElement, app: XCUIApplication) -> Bool {
        return AdeptApp.sidebarOutline(app: app).outlineRows.containing(NSPredicate(format: "label == %@", row.label)).firstMatch.isSelected
    }
}
