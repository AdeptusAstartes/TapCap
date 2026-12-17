//
//  AndroidTestChoiceTests.swift
//  Adept
//
//  Created on 12/17/26.
//

import Testing
@testable import AdeptCore

struct AndroidTestChoiceTests {

    @Test func classesComeBeforeTheirTests() {
        let choices = AndroidTestChoice.choices(tests: [
            AndroidTest(id: "com.example.app.LoginTest#login", usesComposeTools: false),
            AndroidTest(id: "com.example.app.LoginTest#logout", usesComposeTools: false),
            AndroidTest(id: "com.example.app.CartTest#add", usesComposeTools: false)
        ])

        #expect(choices == [
            AndroidTestChoice(id: "com.example.app.LoginTest", title: "All of LoginTest", isRecordable: true),
            AndroidTestChoice(id: "com.example.app.LoginTest#login", title: "LoginTest/login", isRecordable: true),
            AndroidTestChoice(id: "com.example.app.LoginTest#logout", title: "LoginTest/logout", isRecordable: true),
            AndroidTestChoice(id: "com.example.app.CartTest#add", title: "CartTest/add", isRecordable: true)
        ])
    }

    // Compose's own test tools run on a simulated clock, too fast to watch.
    @Test func composeTestsAreNotRecordable() {
        let choices = AndroidTestChoice.choices(tests: [
            AndroidTest(id: "com.example.app.ComposeTest#one", usesComposeTools: true),
            AndroidTest(id: "com.example.app.ComposeTest#two", usesComposeTools: true)
        ])

        #expect(choices.count == 3)
        #expect(choices.allSatisfy { choice in
            return !choice.isRecordable
        })
    }
}
