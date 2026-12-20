//
//  XcodeProjectManagerTests.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation
import Testing
@testable import TapCapCore

struct XcodeProjectManagerTests {

    private func makeFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("tapcap-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    @Test func findsProjectsNearTheTopOfAFolder() throws {
        let folder = try self.makeFolder()

        for path in ["App.xcodeproj", "App.xcworkspace", "ios/Gestures.xcodeproj", "Pods/Pods.xcodeproj", "a/b/Deep.xcodeproj"] {
            try FileManager.default.createDirectory(at: folder.appendingPathComponent(path), withIntermediateDirectories: true)
        }

        let names = XcodeProjectManager().projects(in: folder).map { url in
            return String(url.path.dropFirst(folder.standardizedFileURL.path.count + 1))
        }

        // The workspace hides its project; Pods and folders two deep are skipped.
        #expect(names == ["App.xcworkspace", "ios/Gestures.xcodeproj"])
    }

    @Test func fingerprintChangesOnlyWithContent() throws {
        let folder = try self.makeFolder()
        let file = folder.appendingPathComponent("PreviewTests.swift")
        try Data("func testPreview() {}".utf8).write(to: file)

        // A project TapCap can't read: everything in its folder counts.
        let inputs = UITestInputs.find(project: folder.appendingPathComponent("Missing.xcodeproj"), scheme: "App")
        #expect(!inputs.isPrecise)

        let first = inputs.fingerprint(xcodeVersion: "27.2")

        // Saved again unchanged: same fingerprint. A new Xcode or new contents: different.
        try Data("func testPreview() {}".utf8).write(to: file)
        #expect(inputs.fingerprint(xcodeVersion: "27.2", known: first.hashes).fingerprint == first.fingerprint)
        #expect(inputs.fingerprint(xcodeVersion: "27.3", known: first.hashes).fingerprint != first.fingerprint)

        try Data("func testPreview() {}\nfunc testMore() {}".utf8).write(to: file)
        #expect(inputs.fingerprint(xcodeVersion: "27.2", known: first.hashes).fingerprint != first.fingerprint)
    }

    @Test func listsTestsFromXcodebuildsEnumeration() throws {
        // Real `-enumerate-tests -test-enumeration-style hierarchical` output (Xcode 27.2), as
        // written to its output file.
        let output = """
        {
          "errors" : [

          ],
          "values" : [
            {
              "children" : [
                {
                  "children" : [
                    {
                      "children" : [
                        {
                          "kind" : "test",
                          "name" : "testJourney()"
                        }
                      ],
                      "kind" : "class",
                      "name" : "JourneyUITests"
                    }
                  ],
                  "kind" : "target",
                  "name" : "GesturesUITests"
                }
              ],
              "kind" : "plan",
              "name" : "Gestures"
            }
          ]
        }
        """

        #expect(try XcodeProjectManager().tests(enumeration: output) == ["GesturesUITests/JourneyUITests/testJourney"])
    }

    /// xcodebuild's real list for a scheme that skips JourneyUITests: it's listed, marked disabled.
    @Test func testsTheSchemeSkipsAreLeftOut() throws {
        let output = """
        {
          "errors" : [],
          "values" : [
            {
              "children" : [
                {
                  "children" : [
                    {
                      "children" : [
                        {
                          "disabled" : true,
                          "kind" : "test",
                          "name" : "testJourney()"
                        }
                      ],
                      "disabled" : true,
                      "kind" : "class",
                      "name" : "JourneyUITests"
                    },
                    {
                      "children" : [
                        {
                          "kind" : "test",
                          "name" : "testLikeTwice()"
                        }
                      ],
                      "kind" : "class",
                      "name" : "LikeUITests"
                    }
                  ],
                  "kind" : "target",
                  "name" : "GesturesUITests"
                }
              ],
              "kind" : "plan",
              "name" : "Like"
            }
          ]
        }
        """

        #expect(try XcodeProjectManager().tests(enumeration: output) == ["GesturesUITests/LikeUITests/testLikeTwice"])
    }

    @Test func everythingIgnoresWhatXcodeHasOpen() throws {
        let folder = try self.makeFolder()
        let project = folder.appendingPathComponent("App.xcodeproj")
        let state = project.appendingPathComponent("xcuserdata/someone.xcuserdatad/UserInterfaceState.xcuserstate")
        try FileManager.default.createDirectory(at: state.deletingLastPathComponent(), withIntermediateDirectories: true)
        let source = folder.appendingPathComponent("App.swift")
        try Data("let a = 1".utf8).write(to: source)

        let everything = UITestInputs.everything(project: project)
        let before = everything.stamp(xcodeVersion: "27.2")

        // Xcode rewrites this file all the time.
        try Data("window positions".utf8).write(to: state)
        #expect(everything.stamp(xcodeVersion: "27.2") == before)

        try Data("let a = 10".utf8).write(to: source)
        #expect(everything.stamp(xcodeVersion: "27.2") != before)
    }

    @Test func changesWhileListingLeadToAnotherCheck() {
        var followUps = TestListFollowUps()
        let time = Date(timeIntervalSince1970: 0)

        // Nothing changed meanwhile: done.
        let unchanged = followUps.finished(at: time)
        #expect(!unchanged)

        // Two changes during a list: one check afterwards, not two.
        let first = followUps.changed(isListing: true, at: time)
        let second = followUps.changed(isListing: true, at: time)
        let after = followUps.finished(at: time)
        let afterThat = followUps.finished(at: time)
        #expect(!first && !second)
        #expect(after)
        #expect(!afterThat)
    }

    @Test func aProjectThatChangesItselfDoesntBuildForever() {
        var followUps = TestListFollowUps()
        var time = Date(timeIntervalSince1970: 0)
        var checks = 0

        // Every build changes a file, as a script that writes a version number would.
        for build in 1...20 {
            time += 10
            _ = followUps.changed(isListing: true, at: time)

            if followUps.finished(at: time) {
                checks = build
            }
        }

        #expect(checks == TestListFollowUps.limit)

        // After a quiet spell, a person's change counts again.
        let later = followUps.changed(isListing: false, at: time + 10)
        #expect(later)
    }
}
