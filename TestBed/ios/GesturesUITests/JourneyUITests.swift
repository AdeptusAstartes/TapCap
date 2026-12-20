//
//  JourneyUITests.swift
//  TapCap
//
//  Created on 12/16/26.
//

import XCTest

/// The test bed's journey: the same steps, in the same order, as `TestBed/maestro/journey.yaml` and the
/// Android app's `JourneyTest`. Maestro can't pinch, so its flow skips the two pinches.
final class JourneyUITests: XCTestCase {
    override func setUp() {
        self.continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
    }

    @MainActor
    func testJourney() {
        let app = XCUIApplication()
        app.launch()

        // Tap: like three times.
        let like = app.buttons["likeButton"]
        for tapNumber in 1...3 {
            like.tap()
            XCTAssertEqual(app.staticTexts["likeCount"].label, tapNumber == 1 ? "1 like" : "\(tapNumber) likes")
        }

        // Swipe: up twice, down once.
        app.tabBars.buttons["Swipe"].tap()
        let list = app.scrollViews["swatchList"]
        list.swipeUp()
        list.swipeUp()
        list.swipeDown()

        // Drag: the card straight up.
        app.tabBars.buttons["Drag"].tap()
        let card = app.descendants(matching: .any)["dragCard"].firstMatch
        let start = card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.2, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -180)))

        // Hold: long enough to pin.
        app.tabBars.buttons["Hold"].tap()
        app.buttons["holdButton"].press(forDuration: 1.5)
        XCTAssertEqual(app.staticTexts["holdState"].label, "Pinned")

        // Zoom: pinch out.
        app.tabBars.buttons["Zoom"].tap()
        let picture = app.descendants(matching: .any)["zoomPicture"].firstMatch
        let zoomScale = app.staticTexts["zoomScale"]
        picture.pinch(withScale: 2.5, velocity: 2)
        let zoomedIn = zoomScale.label
        XCTAssertNotEqual(zoomedIn, "1.0×")

        // Landscape: pinch back in, like twice more, swipe the list once.
        XCUIDevice.shared.orientation = .landscapeLeft

        // iOS ignores touches while the screen turns, and XCUITest doesn't always wait for it to finish.
        Thread.sleep(forTimeInterval: 1)
        picture.pinch(withScale: 0.5, velocity: -2)
        XCTAssertNotEqual(zoomScale.label, zoomedIn)
        app.tabBars.buttons["Tap"].tap()
        like.tap()
        like.tap()
        XCTAssertEqual(app.staticTexts["likeCount"].label, "5 likes")
        app.tabBars.buttons["Swipe"].tap()
        list.swipeUp()

        XCUIDevice.shared.orientation = .portrait
    }
}
