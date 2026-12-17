//
//  AndroidTestChoice.swift
//  Adept
//
//  Created on 12/17/26.
//

/// Something in an Android module that can be recorded: one test, or all of a class's.
public struct AndroidTestChoice: Equatable, Identifiable, Sendable {

    /// What Android and the Adept file's `test` call it: "com.example.app.JourneyTest#journey", or the
    /// class alone.
    public var id: String

    /// "All of JourneyTest", or "JourneyTest/journey".
    public var title: String

    /// Always true now, until nothing uses it.
    public var isRecordable: Bool {
        return true
    }

    /// Everything that can be chosen from a module's tests, in their order. A class comes before its
    /// tests if it has more than one: otherwise it would be the same choice twice.
    public static func choices(tests: [AndroidTest]) -> [AndroidTestChoice] {
        var choices: [AndroidTestChoice] = []
        var seen: Set<String> = []

        for test in tests {
            let className = Self.className(test: test)

            if seen.insert(className).inserted {
                let siblings = tests.filter { other in
                    return Self.className(test: other) == className
                }

                if siblings.count > 1 {
                    choices.append(AndroidTestChoice(id: className, title: "All of \(Self.shortName(className: className))"))
                }
            }

            // A whole class, like a suite: its tests can't be listed.
            if test.id == className {
                choices.append(AndroidTestChoice(id: className, title: "All of \(Self.shortName(className: className))"))
                continue
            }

            let method = test.id.dropFirst(className.count + 1)
            choices.append(AndroidTestChoice(id: test.id, title: "\(Self.shortName(className: className))/\(method)"))
        }

        return choices
    }

    private static func className(test: AndroidTest) -> String {
        return String(test.id.prefix { character in
            return character != "#"
        })
    }

    /// The class without its package, which is the same for most of a module's tests.
    private static func shortName(className: String) -> String {
        return className.split(separator: ".").last.map { name in
            return String(name)
        } ?? className
    }
}
