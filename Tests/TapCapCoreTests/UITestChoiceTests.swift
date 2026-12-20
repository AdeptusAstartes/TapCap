//
//  UITestChoiceTests.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Testing
@testable import TapCapCore

struct UITestChoiceTests {

    private func titles(tests: [String]) -> [String] {
        return UITestChoice.choices(tests: tests).map { choice in
            return choice.title
        }
    }

    @Test func classesAndTargetsComeBeforeTheirTests() {
        let choices = UITestChoice.choices(tests: ["UITests/LoginTests/testLogin", "UITests/LoginTests/testLogout", "UITests/CartTests/testAdd"])
        let ids = choices.map { choice in
            return choice.id
        }

        #expect(ids == ["UITests", "UITests/LoginTests", "UITests/LoginTests/testLogin", "UITests/LoginTests/testLogout", "UITests/CartTests/testAdd"])
        #expect(choices.first?.title == "All of UITests")
        #expect(choices[1].title == "All of LoginTests")
        #expect(choices[2].title == "LoginTests/testLogin")
    }

    // With one test in a class, or one class in a target, the group would be the same choice twice.
    @Test func groupsOfOneAreLeftOut() {
        #expect(self.titles(tests: ["UITests/LoginTests/testLogin"]) == ["LoginTests/testLogin"])
        #expect(self.titles(tests: ["UITests/LoginTests/testLogin", "UITests/LoginTests/testLogout"]) == ["All of LoginTests", "LoginTests/testLogin", "LoginTests/testLogout"])
        #expect(self.titles(tests: []).isEmpty)
    }

    // Two targets can have a class with the same name.
    @Test func sameClassInTwoTargetsStaysApart() {
        let ids = UITestChoice.choices(tests: ["A/LaunchTests/testOne", "A/LaunchTests/testTwo", "B/LaunchTests/testOne"]).map { choice in
            return choice.id
        }
        #expect(ids == ["A/LaunchTests", "A/LaunchTests/testOne", "A/LaunchTests/testTwo", "B/LaunchTests/testOne"])
    }
}
