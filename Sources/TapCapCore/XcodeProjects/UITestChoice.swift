//
//  UITestChoice.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

/// Something in a scheme that can be recorded: one test, all of a class's tests, or all of a target's.
public enum UITestChoice: Equatable, Identifiable, Sendable {
    case target(String)
    case testClass(target: String, name: String)
    case test(String)

    /// What `xcodebuild -only-testing` and the TapCap file's `test` call it: "Target",
    /// "Target/Class", or "Target/Class/testMethod".
    public var id: String {
        switch self {
        case .target(let name):
            return name

        case .testClass(let target, let name):
            return "\(target)/\(name)"

        case .test(let id):
            return id
        }
    }

    /// "All of LoginTests", or "LoginTests/testLogin". A test's target is left out, since it's the same
    /// for most of a project's tests.
    public var title: String {
        switch self {
        case .target(let name), .testClass(_, let name):
            return "All of \(name)"

        case .test(let id):
            return id.split(separator: "/").dropFirst().joined(separator: "/")
        }
    }

    /// Everything that can be chosen from a scheme's tests ("Target/Class/testMethod"), in their
    /// order. A class comes before its tests if it has more than one, and a target before its classes
    /// if it has more than one: otherwise it would be the same choice twice.
    public static func choices(tests: [String]) -> [UITestChoice] {
        return Self.grouped(tests: tests, depth: 1).flatMap { target in
            let classes = Self.grouped(tests: target.tests, depth: 2)
            let choices = classes.flatMap { testClass in
                let tests = testClass.tests.map { test in
                    return UITestChoice.test(test)
                }

                return tests.count > 1 ? [.testClass(target: target.name, name: testClass.name)] + tests : tests
            }

            return classes.count > 1 ? [.target(target.name)] + choices : choices
        }
    }

    /// Tests grouped by one part of their names (1: the target, 2: the class), in the order the groups
    /// first appear.
    private static func grouped(tests: [String], depth: Int) -> [(name: String, tests: [String])] {
        var groups: [(name: String, tests: [String])] = []

        for test in tests {
            let name = test.split(separator: "/").prefix(depth).last.map { part in
                return String(part)
            } ?? test

            if let index = groups.firstIndex(where: { group in
                return group.name == name
            }) {
                groups[index].tests.append(test)
            } else {
                groups.append((name, [test]))
            }
        }

        return groups
    }
}
