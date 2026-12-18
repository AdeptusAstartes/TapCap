//
//  LaunchTests.swift
//  Adept
//
//  Created on 12/17/26.
//

import XCTest

/// Clicking through the real app. Each test launches it on an empty home folder of its own.
@MainActor
final class LaunchTests: XCTestCase {

    func testTheStartScreenShowsAtFirstLaunch() throws {
        let app = AdeptApp.launch(test: self)
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10))
    }
}
