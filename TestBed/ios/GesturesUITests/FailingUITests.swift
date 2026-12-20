//
//  FailingUITests.swift
//  TapCap
//
//  Created on 12/18/26.
//

import XCTest

/// Fails on purpose, for TapCap's test of a failed take: two likes, then it expects three, like
/// `maestro/failing/likes-three.yaml`. The Gestures and Like schemes skip it; the Like Fails scheme runs it.
final class FailingUITests: XCTestCase {

    @MainActor
    func testLikesThree() {
        let app = XCUIApplication()
        app.launch()

        let like = app.buttons["likeButton"]
        like.tap()
        like.tap()
        XCTAssertEqual(app.staticTexts["likeCount"].label, "3 likes")
    }
}
