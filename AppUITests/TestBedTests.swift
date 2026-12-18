//
//  TestBedTests.swift
//  Adept
//
//  Created on 12/17/26.
//

import XCTest

/// Opens the test beds in the real app and checks the left panel lists exactly what's in them (see
/// TestBed/README.md and TestProjects/README.md), and that picking one picks it.
@MainActor
final class TestBedTests: XCTestCase {

    /// TestBed has flows, iOS tests and Android tests; choosing flows lists only the flows. config.yaml
    /// isn't one, and the helper in subflows/ is in its folder.
    func testTestBedsFlows() throws {
        let app = AdeptApp.launch(test: self)
        AdeptApp.open(project: "TestBed", kind: "Maestro flows", app: app)
        XCTAssertTrue(AdeptApp.waitForSidebar(row: "like.yaml", app: app, timeout: 10))
        XCTAssertEqual(AdeptApp.sidebar(app: app), ["Flows in maestro", "journey.yaml", "like.yaml", "scroll.yaml", "subflows (1)"])

        app.windows.firstMatch.outlines["Sidebar"].disclosureTriangles.firstMatch.click()
        XCTAssertTrue(AdeptApp.waitForSidebar(row: "start.yaml", app: app, timeout: 5))
        XCTAssertEqual(AdeptApp.sidebar(app: app).suffix(2), ["subflows (1)", "start.yaml"])

        app.windows.firstMatch.outlines["Sidebar"].buttons["like.yaml"].click()
        let file = try AdeptApp.adeptFile(app: app)
        XCTAssertEqual(file["runner"] as? String, "maestro")
        XCTAssertTrue((file["flow"] as? String ?? "").hasSuffix("maestro/like.yaml"), "Picked: \(file["flow"] ?? "nothing")")
    }

    /// TestBed/ios has a workspace beside its project, as CocoaPods makes, so the workspace is what's
    /// listed; and two schemes, so a menu chooses between them. Listing iOS tests builds them, so this
    /// takes a minute the first time.
    func testTestBedsIOSTests() throws {
        let app = AdeptApp.launch(test: self)
        AdeptApp.open(project: "TestBed", kind: "iOS UI tests", app: app)
        self.checkIOSTests(heading: "UI Tests in Gestures.xcworkspace", app: app)
    }

    /// The project opened by itself, rather than the folder with its workspace.
    func testAnXcodeProjectOpenedDirectly() throws {
        let app = AdeptApp.launch(test: self)
        AdeptApp.open(project: "TestBed/ios/Gestures.xcodeproj", kind: nil, app: app)
        self.checkIOSTests(heading: "UI Tests in Gestures.xcodeproj", app: app)
    }

    /// Both schemes' tests, and picking one.
    private func checkIOSTests(heading: String, app: XCUIApplication) {
        XCTAssertTrue(AdeptApp.waitForSidebar(row: "LikeUITests/testLikeTwice", app: app, timeout: 300))
        XCTAssertEqual(AdeptApp.sidebar(app: app), [
            heading, "Menu: Gestures", "All of GesturesUITests", "JourneyUITests/testJourney", "LikeUITests/testLikeTwice"
        ])

        // The Like scheme skips the journey.
        AdeptApp.choose(item: "Like", inMenuShowing: "Gestures", app: app)
        XCTAssertTrue(AdeptApp.waitForSidebar(row: "LikeUITests/testLikeTwice", app: app, timeout: 300))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(AdeptApp.sidebar(app: app), [heading, "Menu: Like", "LikeUITests/testLikeTwice"])

        AdeptApp.sidebarOutline(app: app).buttons["LikeUITests/testLikeTwice"].click()
        let file = (try? AdeptApp.adeptFile(app: app)) ?? [:]
        XCTAssertEqual(file["runner"] as? String, "xcuitest")
        XCTAssertEqual(file["scheme"] as? String, "Like")
        XCTAssertEqual(file["test"] as? String, "GesturesUITests/LikeUITests/testLikeTwice")
    }

    /// The Compose test is listed too: it can be picked, and its take explains why it has no touches.
    func testTestBedsAndroidTests() throws {
        let app = AdeptApp.launch(test: self)
        AdeptApp.open(project: "TestBed", kind: "Android UI tests", app: app)
        XCTAssertTrue(AdeptApp.waitForSidebar(row: "JourneyTest/journey", app: app, timeout: 300))
        XCTAssertEqual(AdeptApp.sidebar(app: app), [
            "Android Tests in android", "ComposeJourneyTest/journey", "EspressoTest/gestures", "JourneyTest/journey"
        ])

        app.windows.firstMatch.outlines["Sidebar"].buttons["EspressoTest/gestures"].click()
        let file = try AdeptApp.adeptFile(app: app)
        XCTAssertEqual(file["runner"] as? String, "instrumented")
        XCTAssertEqual(file["module"] as? String, ":app")
        XCTAssertEqual(file["variant"] as? String, "debug")
        XCTAssertEqual(file["test"] as? String, "com.example.gestures.EspressoTest#gestures")
    }

    /// Two modules, and an app with free and paid versions where one test is only in the free one.
    func testAndroidVariants() throws {
        let app = AdeptApp.launch(test: self)
        AdeptApp.open(project: "TestProjects/android-variants", kind: nil, app: app)
        XCTAssertTrue(AdeptApp.waitForSidebar(row: "FreeOnlyTest/taps", app: app, timeout: 300))
        XCTAssertTrue(AdeptApp.waitForSidebarMenu(showing: "freeDebug", app: app, timeout: 300))
        XCTAssertEqual(AdeptApp.sidebar(app: app), [
            "Android Tests in android-variants", "Menu: :app", "Menu: freeDebug", "EveryVariantTest/taps", "FreeOnlyTest/taps"
        ])

        AdeptApp.choose(item: "paidDebug", inMenuShowing: "freeDebug", app: app)
        XCTAssertEqual(AdeptApp.sidebar(app: app), [
            "Android Tests in android-variants", "Menu: :app", "Menu: paidDebug", "EveryVariantTest/taps"
        ])

        AdeptApp.choose(item: ":library", inMenuShowing: ":app", app: app)
        XCTAssertTrue(AdeptApp.waitForSidebar(row: "TapButtonTest/taps", app: app, timeout: 300))
        XCTAssertEqual(AdeptApp.sidebar(app: app), [
            "Android Tests in android-variants", "Menu: :library", "TapButtonTest/taps"
        ])

        app.windows.firstMatch.outlines["Sidebar"].buttons["TapButtonTest/taps"].click()
        let file = try AdeptApp.adeptFile(app: app)
        XCTAssertEqual(file["module"] as? String, ":library")
        XCTAssertEqual(file["variant"] as? String, "debug")
        XCTAssertEqual(file["test"] as? String, "com.example.library.TapButtonTest#taps")
    }

    // MARK: - One kind of test, opened by its folder
    /// Only flows: nothing to choose.
    func testTheMaestroFolderAlone() throws {
        let app = AdeptApp.launch(test: self)
        AdeptApp.open(project: "TestBed/maestro", kind: nil, app: app)
        XCTAssertTrue(AdeptApp.waitForSidebar(row: "like.yaml", app: app, timeout: 10))
        XCTAssertEqual(AdeptApp.sidebar(app: app), ["Flows in maestro", "journey.yaml", "like.yaml", "scroll.yaml", "subflows (1)"])
    }

    func testTheIOSFolderAlone() throws {
        let app = AdeptApp.launch(test: self)
        AdeptApp.open(project: "TestBed/ios", kind: nil, app: app)
        XCTAssertTrue(AdeptApp.waitForSidebar(row: "LikeUITests/testLikeTwice", app: app, timeout: 300))
        XCTAssertEqual(AdeptApp.sidebar(app: app).first, "UI Tests in Gestures.xcworkspace")
    }

    func testTheAndroidFolderAlone() throws {
        let app = AdeptApp.launch(test: self)
        AdeptApp.open(project: "TestBed/android", kind: nil, app: app)
        XCTAssertTrue(AdeptApp.waitForSidebar(row: "JourneyTest/journey", app: app, timeout: 300))
        XCTAssertEqual(AdeptApp.sidebar(app: app), [
            "Android Tests in android", "ComposeJourneyTest/journey", "EspressoTest/gestures", "JourneyTest/journey"
        ])
    }

    /// TestProjects holds android-variants directly, and maestro-variety's flows are two folders down,
    /// deeper than Adept looks: so it's an Android project, and there's nothing to choose.
    func testTheTestProjectsFolder() throws {
        let app = AdeptApp.launch(test: self)
        AdeptApp.open(project: "TestProjects", kind: nil, app: app)
        XCTAssertTrue(AdeptApp.waitForSidebar(row: "FreeOnlyTest/taps", app: app, timeout: 300))
        XCTAssertEqual(AdeptApp.sidebar(app: app).first, "Android Tests in android-variants")
        XCTAssertFalse(AdeptApp.sidebar(app: app).contains { line in
            return line.hasPrefix("Flows in")
        })
    }

    // MARK: - Two kinds of test
    func testFlowsAndIOSTests() throws {
        let app = AdeptApp.launch(test: self)
        let project = try AdeptApp.combine(parts: ["maestro", "ios"], app: app)
        self.checkKinds(project: project, expected: ["Maestro flows", "iOS UI tests"], app: app)
    }

    func testFlowsAndAndroidTests() throws {
        let app = AdeptApp.launch(test: self)
        let project = try AdeptApp.combine(parts: ["maestro", "android"], app: app)
        self.checkKinds(project: project, expected: ["Maestro flows", "Android UI tests"], app: app)
    }

    func testIOSAndAndroidTests() throws {
        let app = AdeptApp.launch(test: self)
        let project = try AdeptApp.combine(parts: ["ios", "android"], app: app)
        self.checkKinds(project: project, expected: ["iOS UI tests", "Android UI tests"], app: app)
    }

    /// Asks with exactly these kinds, and the first lists its tests.
    private func checkKinds(project: String, expected: [String], app: XCUIApplication) {
        let sheet = AdeptApp.startOpening(project: project, app: app)
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        let kinds = sheet.radioButtons.allElementsBoundByIndex.map { button in
            return button.label
        }
        XCTAssertEqual(kinds, expected)

        // The last kind: the first is chosen to start with, and this checks the choice is used.
        sheet.radioButtons[expected[1]].click()
        sheet.buttons["Create"].click()
        let row = expected[1] == "iOS UI tests" ? "LikeUITests/testLikeTwice" : "JourneyTest/journey"
        XCTAssertTrue(AdeptApp.waitForSidebar(row: row, app: app, timeout: 300), "\(AdeptApp.sidebar(app: app))")
        XCTAssertFalse(AdeptApp.sidebar(app: app).contains("like.yaml"))
    }

    // MARK: - Switching kinds
    /// Project Settings goes through every kind TestBed has, and back.
    func testSwitchingThroughEveryKind() throws {
        let app = AdeptApp.launch(test: self)
        AdeptApp.open(project: "TestBed", kind: "Maestro flows", app: app)
        XCTAssertTrue(AdeptApp.waitForSidebar(row: "like.yaml", app: app, timeout: 10))

        for (kind, row) in [("iOS UI tests", "LikeUITests/testLikeTwice"), ("Android UI tests", "JourneyTest/journey"), ("Maestro flows", "like.yaml")] {
            AdeptApp.menu(item: "Project Settings…", app: app)
            let sheet = app.windows.firstMatch.sheets.firstMatch
            XCTAssertTrue(sheet.waitForExistence(timeout: 5))
            sheet.radioButtons[kind].click()
            sheet.buttons["Save"].click()
            XCTAssertTrue(AdeptApp.waitForSidebar(row: row, app: app, timeout: 300), "\(kind): \(AdeptApp.sidebar(app: app))")
        }
    }

    // MARK: - Maestro's rules
    /// Two folders of flows; a config.yaml that reaches into a subfolder; a flow for a website; a flow with
    /// a mistake in it; a helper two folders down; and YAML files that aren't flows.
    func testMaestroVariety() throws {
        let app = AdeptApp.launch(test: self)
        AdeptApp.open(project: "TestProjects/maestro-variety", kind: nil, app: app)
        XCTAssertTrue(AdeptApp.waitForSidebar(row: "home.yaml", app: app, timeout: 10))
        XCTAssertEqual(AdeptApp.sidebar(app: app), [
            "Flows in app-flows", "broken.yaml", "checkout.yaml", "login.yaml", "onboarding/welcome.yaml", "helpers/deep (1)",
            "Flows in web-flows", "home.yaml"
        ])

        AdeptApp.sidebarOutline(app: app).disclosureTriangles.firstMatch.click()
        XCTAssertTrue(AdeptApp.waitForSidebar(row: "reset.yaml", app: app, timeout: 5))

        AdeptApp.sidebarOutline(app: app).buttons["onboarding/welcome.yaml"].click()
        XCTAssertTrue((try AdeptApp.adeptFile(app: app)["flow"] as? String ?? "").hasSuffix("app-flows/onboarding/welcome.yaml"))
    }

    // MARK: - An Adept file
    /// Opening a project's Adept file opens the project, with its test picked.
    func testOpeningAnAdeptFile() throws {
        let app = AdeptApp.launch(test: self)
        AdeptApp.open(project: "TestBed", kind: "Maestro flows", app: app)
        XCTAssertTrue(AdeptApp.waitForSidebar(row: "scroll.yaml", app: app, timeout: 10))
        AdeptApp.sidebarOutline(app: app).buttons["scroll.yaml"].click()
        let file = try AdeptApp.adeptFileURL(app: app)
        AdeptApp.menu(item: "Close Project", app: app)

        AdeptApp.openFile(path: file.path, app: app)
        XCTAssertTrue(AdeptApp.waitForSidebar(row: "like.yaml", app: app, timeout: 10))
        XCTAssertEqual(AdeptApp.pickedFlow(app: app), "scroll.yaml")
    }
}
