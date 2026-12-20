//
//  TestBeganTests.swift
//  TapCap
//
//  Created on 12/19/26.
//

import Testing
@testable import TapCapCore

/// Recording waits for these lines, so the seconds a tool takes to start up aren't in the video.
struct TestBeganTests {

    // Real lines from `maestro test` 2.14.0.
    @Test func maestroSaysWhenTheFlowBegins() {
        #expect(!Maestro.saysFlowBegan(line: "Running on iPhone 18 Pro Max - iOS 27.2 - 8FBDD7CA-A2EC-462A-B37C-567414E9D6B4"))
        #expect(Maestro.saysFlowBegan(line: " > Flow Like twice"))
        #expect(!Maestro.saysFlowBegan(line: "  Launch app \"com.example.gestures\" with clear state... COMPLETED"))
    }

    // `am instrument -r`: a status block per test, its code 1 when it starts and 0 when it passes.
    @Test func amInstrumentSaysWhenATestBegins() {
        #expect(!InstrumentedTestRun.saysTestBegan(line: "INSTRUMENTATION_STATUS: test=journey"))
        #expect(InstrumentedTestRun.saysTestBegan(line: "INSTRUMENTATION_STATUS_CODE: 1"))
        #expect(!InstrumentedTestRun.saysTestBegan(line: "INSTRUMENTATION_STATUS_CODE: 0"))
        #expect(!InstrumentedTestRun.saysTestBegan(line: "INSTRUMENTATION_CODE: -1"))
    }

    @Test func xcodebuildSaysWhenATestBegins() {
        #expect(XCUITestRunner.saysTestBegan(line: "Test Case '-[GesturesUITests.GesturesUITests testLikeTwice]' started."))
        #expect(XCUITestRunner.saysTestBegan(line: "Test case 'GesturesUITests.testLikeTwice()' started on 'Clone 1 of iPhone 18 Pro'"))
        #expect(!XCUITestRunner.saysTestBegan(line: "Test Suite 'GesturesUITests' started at 2026-12-19 11:30:00.000."))
        #expect(!XCUITestRunner.saysTestBegan(line: "Test Case '-[GesturesUITests.GesturesUITests testLikeTwice]' passed (4.2 seconds)."))
    }
}
