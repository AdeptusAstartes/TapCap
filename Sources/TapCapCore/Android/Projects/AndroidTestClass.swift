//
//  AndroidTestClass.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

/// A class in a Kotlin or Java test file (see `AndroidTestFile`).
struct AndroidTestClass: Equatable {

    /// Its full name: "com.example.app.JourneyTest". One inside another is "com.example.app.Outer$Inner".
    var id: String

    /// Its name without the package or the class it's in.
    var name: String

    /// Abstract classes and interfaces, which can't be run themselves.
    var isAbstract = false

    /// Whether it says what runs its tests (`@RunWith`).
    var hasRunner = false

    /// The class it inherits from, without its package.
    var parent: String?

    /// The functions marked `@Test` in it.
    var tests: [String] = []

    /// What can be run in these classes: each one's tests, then the ones it inherits from the others.
    static func tests(classes: [AndroidTestClass]) -> [AndroidTest] {
        return classes.filter { testClass in
            return !testClass.isAbstract
        }.flatMap { testClass in
            var tests = testClass.tests
            var seen: Set<String> = [testClass.id]
            var parent = testClass.parent

            while let name = parent, let found = classes.first(where: { other in
                return other.name == name
            }), seen.insert(found.id).inserted {
                tests += found.tests.filter { test in
                    return !tests.contains(test)
                }
                parent = found.parent
            }

            // A suite, or tests inherited from a library: there's something to run, but not what.
            if tests.isEmpty && testClass.hasRunner {
                return [AndroidTest(id: testClass.id)]
            }

            return tests.map { test in
                return AndroidTest(id: "\(testClass.id)#\(test)")
            }
        }
    }
}
