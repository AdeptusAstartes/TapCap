//
//  AppHomeTests.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation
import Testing

/// The tests run the app on a home folder of their own, so they never see or change the person's projects,
/// settings and takes. The scheme sets `CFFIXED_USER_HOME`.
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
}
