//
//  AndroidProjectTests.swift
//  Adept
//
//  Created on 12/17/26.
//

import Foundation
import Testing
@testable import AdeptCore

struct AndroidProjectTests {

    // MARK: - Finding tests
    @Test func findsKotlinTests() {
        let source = """
        package com.example.app

        import org.junit.Test

        // @Test fun commentedOut() {}
        abstract class BaseTest {
            @Test
            fun inherited() {}
        }

        @RunWith(AndroidJUnit4::class)
        class LoginTest : BaseTest() {
            @get:Rule
            val rule = ActivityScenarioRule(MainActivity::class.java)

            @Before
            fun setUp() {}

            @Test
            fun logsIn() = runTest {
                this.helper()
            }

            /* @Test */
            private fun helper() {}

            @Test(timeout = 5_000) fun `shows an error`() {}
        }
        """

        #expect(AndroidTestFile.tests(source: source) == [
            AndroidTest(id: "com.example.app.LoginTest#logsIn", usesComposeTools: false),
            AndroidTest(id: "com.example.app.LoginTest#shows an error", usesComposeTools: false)
        ])
    }

    @Test func findsJavaTests() {
        let source = """
        package com.example.app;

        public class LoginTest {
            @Before
            public void setUp() {}

            @Test
            public void logsIn() throws Exception {}
        }
        """

        #expect(AndroidTestFile.tests(source: source).map(\.id) == ["com.example.app.LoginTest#logsIn"])
    }

    @Test func marksTestsThatUseComposesTools() {
        let source = """
        package com.example.app
        import androidx.compose.ui.test.junit4.createAndroidComposeRule

        class HomeTest {
            @Test
            fun opens() {}
        }
        """

        #expect(AndroidTestFile.tests(source: source) == [AndroidTest(id: "com.example.app.HomeTest#opens", usesComposeTools: true)])
    }

    // MARK: - Reading Gradle's output
    @Test func readsModuleNamesFromGradlesProjects() {
        let project = URL(fileURLWithPath: "/nowhere/App")
        let output = """
        Root project 'App'
        +--- Project ':app'
        \\--- Project ':feature'
             \\--- Project ':feature:login' - Logging in
        """

        let folders = AndroidProjectManager.moduleFolders(output: output, project: project)
        #expect(folders.map(\.path) == [":app", ":feature", ":feature:login"])
        #expect(folders.last?.folder.path == "/nowhere/App/feature/login")
    }

    @Test func readsVariantsFromADryRun() {
        let plan = """
        :app:packageFreeDebugResources SKIPPED
        :app:packageFreeDebug SKIPPED
        :app:connectedFreeDebugAndroidTest SKIPPED
        :app:packagePaidDebug SKIPPED
        :app:connectedPaidDebugAndroidTest SKIPPED
        :app:connectedAndroidTest SKIPPED
        :login:packageDebugResources SKIPPED
        :login:packageDebugAndroidTest SKIPPED
        :login:connectedDebugAndroidTest SKIPPED
        :login:connectedAndroidTest SKIPPED
        """
        let folder = URL(fileURLWithPath: "/nowhere")
        let app = AndroidProjectManager.module(module: AndroidTestModule(path: ":app", folder: folder, variants: [], tests: [], isApp: false), plan: plan)
        let library = AndroidProjectManager.module(module: AndroidTestModule(path: ":login", folder: folder, variants: [], tests: [], isApp: false), plan: plan)

        #expect(app.variants == ["freeDebug", "paidDebug"])
        #expect(app.installTasks(variant: "freeDebug") == [":app:installFreeDebug", ":app:installFreeDebugAndroidTest"])
        #expect(library.variants == ["debug"])
        #expect(library.installTasks(variant: "debug") == [":login:installDebugAndroidTest"])
    }

    @Test func saysWhyGradleFailed() {
        let output = """
        > Task :app:compileDebugKotlin FAILED

        FAILURE: Build failed with an exception.

        * What went wrong:
        Execution failed for task ':app:compileDebugKotlin'.
        > Compilation error. See log for more details

        * Try:
        > Run with --stacktrace option to get the stack trace.
        """

        #expect(Gradle.problem(output: output) == "Execution failed for task ':app:compileDebugKotlin'.\n> Compilation error. See log for more details")
    }

    // MARK: - Running
    @Test func findsTheTestAppOnTheEmulator() {
        let list = """
        instrumentation:com.example.other.test/androidx.test.runner.AndroidJUnitRunner (target=com.example.other)
        instrumentation:com.example.app.test/com.example.app.CustomRunner (target=com.example.app)
        """
        let found = Instrumentation(testApp: "com.example.app.test", list: list)

        #expect(found?.component == "com.example.app.test/com.example.app.CustomRunner")
        #expect(found?.target == "com.example.app")
        #expect(Instrumentation(testApp: "com.example", list: list) == nil)
    }

    /// `am instrument` exits with 0 even when tests fail or there are none.
    @Test func onlyATestThatRanPasses() {
        #expect(InstrumentedTestRun.saysPassed(line: "OK (1 test)"))
        #expect(InstrumentedTestRun.saysPassed(line: "OK (12 tests)"))
        #expect(!InstrumentedTestRun.saysPassed(line: "OK (0 tests)"))
        #expect(!InstrumentedTestRun.saysPassed(line: "Tests run: 1,  Failures: 1"))
    }
}
