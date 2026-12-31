//
//  AndroidProjectTests.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation
import Testing
@testable import TapCapCore

struct AndroidProjectTests {
    private let temporaryFolder = TemporaryFolder()

    // MARK: - Reading code

    /// The IDs of the tests in these files together.
    func tests(kotlin sources: String...) -> [String] {
        return AndroidTestClass.tests(classes: sources.flatMap { source in
            return AndroidTestFile(source: source, isKotlin: true).classes()
        }).map(\.id)
    }

    @Test func findsKotlinTests() {
        #expect(self.tests(kotlin: """
        package com.example.app

        import org.junit.Test

        // @Test fun commentedOut() {}
        @RunWith(AndroidJUnit4::class)
        class LoginTest(private val name: String = "x") {
            @get:Rule
            val rule = ActivityScenarioRule(MainActivity::class.java)

            @Before
            fun setUp() {}

            @Test
            fun logsIn() = runTest {
                this.helper(text = "} class Fake { @Test fun fake() {}")
            }

            /* @Test */
            private fun helper(text: String) {}

            @Test(timeout = 5_000) fun `shows an error`() {}

            @org.junit.Test
            fun logsOut() {}
        }
        """) == ["com.example.app.LoginTest#logsIn", "com.example.app.LoginTest#shows an error", "com.example.app.LoginTest#logsOut"])
    }

    @Test func findsJavaTests() {
        let file = AndroidTestFile(source: """
        package com.example.app;

        public class LoginTest extends com.example.BaseTest<String> {
            @Before
            public void setUp() {}

            @Test
            public void logsIn() throws Exception {}

            public static class WhenSignedOut {
                @Test(expected = Exception.class)
                public void asksToSignIn() {}
            }

            @org.junit.Test
            public void logsOut() {}
        }
        """, isKotlin: false)

        #expect(file.classes() == [
            AndroidTestClass(id: "com.example.app.LoginTest", name: "LoginTest", parent: "BaseTest", tests: ["logsIn", "logsOut"]),
            AndroidTestClass(id: "com.example.app.LoginTest$WhenSignedOut", name: "WhenSignedOut", tests: ["asksToSignIn"])
        ])
    }

    /// The 2024 release of the Kotlin grammar lost the class of every test after code like this.
    @Test func keepsTheClassAfterAnAssignmentToACallsResult() {
        #expect(self.tests(kotlin: """
        class SettingsTest {
            @Test
            fun savesTheSetting() {
                verify(store).isOn = true
            }

            @Test
            fun readsTheSetting() {}
        }
        """) == ["SettingsTest#savesTheSetting", "SettingsTest#readsTheSetting"])
    }

    @Test func findsInheritedTests() {
        let base = """
        package com.example.app.base
        abstract class BaseTest<T>(val name: String) {
            @Test
            fun opens() {}
        }
        """
        let test = """
        package com.example.app
        class HomeTest : Clickable, BaseTest<Int>(name = "home") {
            @Test
            fun scrolls() {}
        }

        class EmptyTest : BaseTest<Int>(name = "empty")
        """

        #expect(self.tests(kotlin: base, test) == ["com.example.app.HomeTest#scrolls", "com.example.app.HomeTest#opens", "com.example.app.EmptyTest#opens"])
    }

    /// There are no tests to find in a suite, but it can be run as a whole.
    @Test func listsASuiteAsAWhole() {
        #expect(self.tests(kotlin: """
        package com.example.app
        @RunWith(Suite::class)
        @Suite.SuiteClasses(LoginTest::class, HomeTest::class)
        class AllTests

        class NotATest
        """) == ["com.example.app.AllTests"])
        #expect(AndroidTestChoice.choices(tests: [AndroidTest(id: "com.example.app.AllTests")]).map(\.title) == ["All of AllTests"])
    }

    // MARK: - Reading projects

    /// Makes a project with an app, a library, and a module without device tests. Its `gradlew` leaves a
    /// file behind if anything runs it.
    func makeProject() throws -> URL {
        let project = try self.temporaryFolder.makeFolder()

        func write(path: String, text: String) throws {
            let url = project.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try text.write(to: url, atomically: true, encoding: .utf8)
        }

        try write(path: "gradlew", text: "touch \"$(dirname \"$0\")/gradle-ran\"")
        try write(path: "app/src/androidTest/kotlin/HomeTest.kt", text: "class HomeTest { @Test fun opens() {} }")
        try write(path: "app/src/androidTestFree/kotlin/AdsTest.kt", text: "class AdsTest { @Test fun shows() {} }")
        try write(path: "app/src/test/kotlin/UnitTest.kt", text: "class UnitTest { @Test fun adds() {} }")
        try write(path: "app/build/src/androidTest/Generated.kt", text: "class Generated { @Test fun no() {} }")
        try write(path: "feature/login/src/androidTest/java/LoginTest.java", text: "class LoginTest { @Test public void logsIn() {} }")
        try write(path: "server/src/test/kotlin/ServerTest.kt", text: "class ServerTest { @Test fun serves() {} }")
        return project
    }

    @Test func readsAProjectWithoutRunningIt() throws {
        let project = try self.makeProject()
        let manager = AndroidProjectManager()

        #expect(manager.isProject(url: project))
        #expect(manager.projects(in: project) == [project.standardizedFileURL])

        let modules = manager.modules(project: project)
        #expect(modules.map(\.path) == [":app", ":feature:login"])
        #expect(modules[0].tests(variant: "freeDebug").map(\.id) == ["HomeTest#opens", "AdsTest#shows"])
        #expect(modules[0].tests(variant: "paidDebug").map(\.id) == ["HomeTest#opens"])
        #expect(modules[1].tests.map(\.id) == ["LoginTest#logsIn"])
        #expect(!FileManager.default.fileExists(atPath: project.appendingPathComponent("gradle-ran").path))
        try FileManager.default.removeItem(at: project)
    }

    /// Plenty of projects use Gradle without being Android ones.
    @Test func aGradleProjectWithoutDeviceTestsIsNotOne() throws {
        let project = try self.makeProject()
        try FileManager.default.removeItem(at: project.appendingPathComponent("app"))
        try FileManager.default.removeItem(at: project.appendingPathComponent("feature"))

        #expect(!AndroidProjectManager().isProject(url: project))
        try FileManager.default.removeItem(at: project)
    }

    // MARK: - Reading Gradle's output
    @Test func readsVariantsFromADryRun() {
        let plan = """
        :app:packageFreeDebugResources SKIPPED
        :app:packageFreeDebug SKIPPED
        :app:packageFreeDebugAndroidTest SKIPPED
        :app:connectedFreeDebugAndroidTest SKIPPED
        :app:packagePaidDebug SKIPPED
        :app:connectedPaidDebugAndroidTest SKIPPED
        :app:connectedAndroidTest SKIPPED
        :app:login:packageDebugResources SKIPPED
        :app:login:packageDebugAndroidTest SKIPPED
        :app:login:connectedDebugAndroidTest SKIPPED
        :app:login:connectedAndroidTest SKIPPED
        """

        #expect(AndroidProjectManager.variants(plan: plan, module: ":app") == ["freeDebug", "paidDebug"])
        #expect(AndroidProjectManager.installTasks(plan: plan, module: ":app", variant: "freeDebug") == [":app:installFreeDebug", ":app:installFreeDebugAndroidTest"])

        // A library has no app to install.
        #expect(AndroidProjectManager.variants(plan: plan, module: ":app:login") == ["debug"])
        #expect(AndroidProjectManager.installTasks(plan: plan, module: ":app:login", variant: "debug") == [":app:login:installDebugAndroidTest"])
    }

    @Test func readsWhereAModuleBuildsTo() {
        #expect(AndroidProjectManager.buildFolder(properties: "asDynamicObject: x\nbuildDir: /nowhere/My App/out\nversion: 1")?.path == "/nowhere/My App/out")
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

    /// A test that runs with several values is "adds[0]", "adds[1]" to Android, so its plain name has to
    /// match those too, but no other test's.
    @Test func choosesATestByPattern() {
        #expect(InstrumentedTestRun.choice(test: "com.example.AllTests") == "-e class 'com.example.AllTests'")
        #expect(InstrumentedTestRun.choice(test: "com.example.SumTest#it's 2")
                == #"-e class 'com.example.SumTest' -e tests_regex '^com\.example\.SumTest#it'\''s 2(\[.*\])?$'"#)
    }
}
