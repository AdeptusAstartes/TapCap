//
//  AppHomeTests.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation
import Testing

/// The tests run the app on a home folder of their own, so they never see or change the person's projects,
/// settings, and takes. The scheme sets `CFFIXED_USER_HOME`.
struct AppHomeTests {

    @Test func theAppUsesItsOwnHomeFolder() {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        #expect(ProcessInfo.processInfo.environment["CFFIXED_USER_HOME"] == home)

        // The real home, from the user record, which the setting doesn't change.
        let real = getpwuid(getuid()).map { record in
            return String(cString: record.pointee.pw_dir)
        }
        #expect(real != nil && home != real)
    }

    /// Settings the app saves never reach the person's own. `CFFIXED_USER_HOME` doesn't move preferences, so
    /// the tests run a build with a bundle ID of its own (the Testing configuration), whose settings are apart.
    @Test func settingsAreKeptApartFromTheRealApps() throws {
        let bundleID = try #require(Bundle.main.bundleIdentifier)
        #expect(bundleID.hasSuffix(".tests"))
        let realID = String(bundleID.dropLast(".tests".count)) as CFString
        let key = "testsWroteHere"
        let value = UUID().uuidString

        UserDefaults.standard.set(value, forKey: key)
        CFPreferencesAppSynchronize(bundleID as CFString)
        defer {
            UserDefaults.standard.removeObject(forKey: key)
        }

        CFPreferencesAppSynchronize(realID)
        #expect(CFPreferencesCopyAppValue(key as CFString, realID) == nil)
    }
}
