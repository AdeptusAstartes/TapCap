//
//  AndroidTestChoiceTests.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Testing
@testable import TapCapCore

struct AndroidTestChoiceTests {

    @Test func classesComeBeforeTheirTests() {
        let choices = AndroidTestChoice.choices(tests: [
            AndroidTest(id: "com.example.app.LoginTest#login"),
            AndroidTest(id: "com.example.app.LoginTest#logout"),
            AndroidTest(id: "com.example.app.CartTest#add")
        ])

        #expect(choices == [
            AndroidTestChoice(id: "com.example.app.LoginTest", title: "All of LoginTest"),
            AndroidTestChoice(id: "com.example.app.LoginTest#login", title: "LoginTest/login"),
            AndroidTestChoice(id: "com.example.app.LoginTest#logout", title: "LoginTest/logout"),
            AndroidTestChoice(id: "com.example.app.CartTest#add", title: "CartTest/add")
        ])
    }
}
