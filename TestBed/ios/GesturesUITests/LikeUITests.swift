//
//  LikeUITests.swift
//  TapCap
//
//  Created on 12/17/26.
//

import XCTest

/// A short test: like twice, like `TestBed/maestro/like.yaml`. It's what the Like scheme runs, so the test
/// bed has a project with two schemes that offer different tests.
final class LikeUITests: XCTestCase {

    @MainActor
    func testLikeTwice() {
        let app = XCUIApplication()
        app.launch()

        let like = app.buttons["likeButton"]
        like.tap()
        like.tap()
        XCTAssertEqual(app.staticTexts["likeCount"].label, "2 likes")
    }
}
