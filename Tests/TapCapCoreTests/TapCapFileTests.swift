//
//  TapCapFileTests.swift
//  TapCap
//
//  Created on 12/15/26.
//

import Foundation
import Testing
@testable import TapCapCore

struct TapCapFileTests {
    private let temporaryFolder = TemporaryFolder()

    private func write(json: String, in folder: URL, name: String = "demo.tapcap.json") throws -> URL {
        let url = folder.appendingPathComponent(name)
        try Data(json.utf8).write(to: url)
        return url
    }

    @Test func newFileIsExhaustiveAndRoundTrips() throws {
        let folder = try self.temporaryFolder.makeFolder()
        let file = TapCapFile.makeProject(workspace: folder, runner: .maestro, url: folder.appendingPathComponent("App.tapcap.json"), takesFolder: folder.appendingPathComponent("takes"))
        try file.save()

        let text = String(decoding: try Data(contentsOf: file.url), as: UTF8.self)
        #expect(text.contains("\"holeSpeed\""))
        #expect(text.contains("\"glitch\""))
        #expect(text.contains("\"springBounce\""))

        let loaded = try TapCapFile.load(url: file.url)
        #expect(loaded.settings == file.settings)
        #expect(loaded.unknownSettings.isEmpty)
    }

    /// A project remembers the person's own preset its style came from. Files from before there were any have none.
    @Test func aCustomPresetsIDIsKept() throws {
        let folder = try self.temporaryFolder.makeFolder()
        var file = TapCapFile.makeProject(workspace: folder, runner: .maestro, url: folder.appendingPathComponent("App.tapcap.json"), takesFolder: folder.appendingPathComponent("takes"))
        file.settings.style.customPresetID = "a-preset"
        try file.save()
        #expect(try TapCapFile.load(url: file.url).settings.style.customPresetID == "a-preset")

        let older = try self.write(json: #"{"tapcap": 6, "flow": "a.yaml", "style": {"presetName": "Bold"}}"#, in: folder)
        #expect(try TapCapFile.load(url: older).settings.style.customPresetID.isEmpty)
    }

    @Test func olderFilesRunMaestro() throws {
        let folder = try self.temporaryFolder.makeFolder()
        let url = try self.write(json: #"{"tapcap": 4, "flow": "a.yaml"}"#, in: folder)
        let file = try TapCapFile.load(url: url)

        #expect(file.settings.runner == .maestro)
        #expect(file.runner is MaestroRunner)
    }

    @Test func aTestHasToBeNamedInFull() throws {
        let folder = try self.temporaryFolder.makeFolder()
        let incomplete = [
            #"{"tapcap": 5, "runner": "xcuitest", "project": "App.xcodeproj", "test": "AppUITests"}"#,
            #"{"tapcap": 5, "runner": "instrumented", "project": ".", "test": "com.example.app.JourneyTest"}"#,
            #"{"tapcap": 5}"#
        ]

        for json in incomplete {
            let url = try self.write(json: json, in: folder)

            #expect(throws: TapCapFileError.self) {
                try TapCapFile.load(url: url)
            }
        }
    }

    @Test func missingSettingsGetDefaults() throws {
        let folder = try self.temporaryFolder.makeFolder()
        let url = try self.write(json: #"{"tapcap": 1, "flow": "flows/a.yaml", "style": {"touchSize": 200, "timing": {"hold": 1}}}"#, in: folder)
        let file = try TapCapFile.load(url: url)

        #expect(file.settings.style.touchSize == 200)
        #expect(file.settings.style.timing.hold == 1)
        #expect(file.settings.style.timing.fadeOut == Timing().fadeOut)
        #expect(file.settings.takesFolder == "~/Movies/TapCap/demo")
        #expect(file.flowURL.path == folder.appendingPathComponent("flows/a.yaml").standardizedFileURL.path)
    }

    @Test func badValueNamesTheSettingAndFile() throws {
        let folder = try self.temporaryFolder.makeFolder()
        let url = try self.write(json: #"{"tapcap": 1, "flow": "a.yaml", "style": {"timing": {"hold": "long"}}}"#, in: folder)

        do {
            _ = try TapCapFile.load(url: url)
            Issue.record("Expected an error")
        } catch {
            let message = String(describing: error)
            #expect(message.contains("style.timing.hold"))
            #expect(message.contains(url.path))
        }
    }

    @Test func unknownIndicatorIsAnError() throws {
        let folder = try self.temporaryFolder.makeFolder()
        let url = try self.write(json: #"{"tapcap": 1, "flow": "a.yaml", "style": {"indicator": "circle"}}"#, in: folder)

        #expect(throws: TapCapFileError.self) {
            try TapCapFile.load(url: url)
        }
    }

    @Test func badColorIsAnError() throws {
        let folder = try self.temporaryFolder.makeFolder()
        let url = try self.write(json: #"{"tapcap": 1, "flow": "a.yaml", "style": {"color": "orange"}}"#, in: folder)

        #expect(throws: TapCapFileError.self) {
            try TapCapFile.load(url: url)
        }
    }

    @Test func unknownSettingsAreReported() throws {
        let folder = try self.temporaryFolder.makeFolder()
        let url = try self.write(json: ##"{"tapcap": 1, "flow": "a.yaml", "style": {"colr": "#FF0000"}}"##, in: folder)
        let file = try TapCapFile.load(url: url)

        #expect(file.unknownSettings == ["style.colr"])
    }

    @Test func formatOneSizeBecomesTouchSize() throws {
        let folder = try self.temporaryFolder.makeFolder()
        let url = try self.write(json: #"{"tapcap": 1, "flow": "a.yaml", "style": {"size": 150}}"#, in: folder)
        let file = try TapCapFile.load(url: url)

        #expect(file.settings.style.touchSize == 150)
        #expect(file.settings.tapcap == TapCapFile.formatVersion)
        #expect(file.unknownSettings.isEmpty)
    }

    @Test func formatFiveRingBurstBecomesRing() throws {
        let folder = try self.temporaryFolder.makeFolder()
        let url = try self.write(json: #"{"tapcap": 5, "flow": "a.yaml", "style": {"indicator": "ringBurst", "ringBurst": {"end": 3}}}"#, in: folder)
        let file = try TapCapFile.load(url: url)

        #expect(file.settings.style.indicator == .ring)
        #expect(file.settings.style.ring.motion == .opens)
        #expect(file.settings.style.ring.opening.end == 3)
        #expect(file.unknownSettings.isEmpty)
    }

    @Test func formatSixHaloBecomesDisc() throws {
        let folder = try self.temporaryFolder.makeFolder()
        let url = try self.write(json: #"{"tapcap": 6, "flow": "a.yaml", "style": {"indicator": "halo", "fillOpacity": 0.1, "outlineOpacity": 0.4, "halo": {"width": 0.2, "softness": 0.25}}}"#, in: folder)
        let file = try TapCapFile.load(url: url)

        #expect(file.settings.style.indicator == .disc)
        #expect(file.settings.style.disc.softness == 0.5)
        #expect(file.settings.style.fillOpacity == 0.4)
        #expect(file.unknownSettings.isEmpty)
    }

    @Test func formatTwoRippleBecomesPulse() throws {
        let folder = try self.temporaryFolder.makeFolder()
        let url = try self.write(json: #"{"tapcap": 2, "flow": "a.yaml", "style": {"ripple": {"enabled": false, "growth": 3}}}"#, in: folder)
        let file = try TapCapFile.load(url: url)

        #expect(file.settings.style.pulse.enabled == false)
        #expect(file.settings.style.pulse.growth == 3)
        #expect(file.unknownSettings.isEmpty)
    }

    @Test func formatThreeEffectsAndStyleSettingsMoveToTheirGroups() throws {
        let folder = try self.temporaryFolder.makeFolder()
        let json = #"{"tapcap": 3, "flow": "a.yaml", "style": {"indicator": "sonar", "neon": {"enabled": true, "wake": 0.3}, "settings": {"sonarRings": 7, "fireTravel": 0.9}}}"#
        let url = try self.write(json: json, in: folder)
        let file = try TapCapFile.load(url: url)

        #expect(file.settings.style.effects.neon.enabled)
        #expect(file.settings.style.effects.neon.wake == 0.3)
        #expect(file.settings.style.ring.echoes.count == 7)
        #expect(file.settings.style.fire.travel == 0.9)
        #expect(file.unknownSettings.isEmpty)
    }

    @Test func newerFormatIsRefused() throws {
        let folder = try self.temporaryFolder.makeFolder()
        let url = try self.write(json: #"{"tapcap": 99, "flow": "a.yaml"}"#, in: folder)

        #expect(throws: TapCapFileError.self) {
            try TapCapFile.load(url: url)
        }
    }
}
