//
//  AndroidTestFile.swift
//  Adept
//
//  Created on 12/17/26.
//

import Foundation

/// Finds the tests in a Kotlin or Java file by reading it, which takes no build. A test is a function
/// marked `@Test` in a class that isn't abstract. Tests a class inherits aren't found, so for those,
/// choose the whole class.
enum AndroidTestFile {

    static func tests(source: String) -> [AndroidTest] {
        let code = Self.withoutComments(source: source)
        let package = code.firstMatch(of: /(?m)^\s*package\s+([\w.]+)/).map { match in
            return "\(match.1)."
        } ?? ""
        let usesComposeTools = code.contains("import androidx.compose.ui.test.")
        var testClass: Substring?
        var isTest = false
        var tests: [AndroidTest] = []

        // In the order they're written: a class, an @Test, or a function (`fun name(` or `void name(`,
        // where Kotlin allows any name in backquotes).
        for part in code.matches(of: /(?<abstract>\babstract\s+)?\bclass\s+(?<class>\w+)|(?<test>@(?:org\.junit\.)?Test\b)|\b(?:fun|void)\s+(?:`(?<quoted>[^`]+)`|(?<function>\w+))\s*\(/) {
            if let name = part.output.class {
                testClass = part.output.abstract == nil ? name : nil
            } else if part.output.test != nil {
                isTest = true
            } else if let name = part.output.quoted ?? part.output.function {
                if isTest, let testClass {
                    tests.append(AndroidTest(id: "\(package)\(testClass)#\(name)", usesComposeTools: usesComposeTools))
                }

                isTest = false
            }
        }

        return tests
    }

    private static func withoutComments(source: String) -> String {
        return source.replacing(/(?s)\/\*.*?\*\//, with: "").replacing(/(?m)\/\/.*$/, with: "")
    }
}
