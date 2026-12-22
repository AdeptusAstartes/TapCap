//
//  SettingTextTests.swift
//  TapCap
//
//  Created on 12/22/26.
//

import Foundation
import Testing
@testable import TapCapCore

/// The app names and explains every style and effect setting from its string catalogs, which the compiler can't
/// check. A setting that's missing from them would show its ID to people.
struct SettingTextTests {
    private struct Catalog: Decodable {
        struct Entry: Decodable {
        }

        let strings: [String: Entry]
    }

    @Test func everySettingIsNamedAndExplained() throws {
        let names = try self.keys(catalog: "CoreNames")
        let texts = try self.keys(catalog: "Localizable")
        let presets = IndicatorKind.allCases.flatMap { kind in
            return TouchStyle.presets(kind: kind)
        }

        let sections = presets.flatMap(\.settings)
        let styleControls = sections.flatMap(\.controls)
        let effectControls = Effect.allCases.flatMap { effect in
            return effect.type.controls
        }

        for section in sections {
            #expect(names.contains(section.title), "\(section.title) isn't in CoreNames.xcstrings")
        }

        for control in styleControls + effectControls {
            #expect(names.contains(control.title), "\(control.title) isn't in CoreNames.xcstrings")
            #expect(texts.contains("setting.\(control.id).help"), "setting.\(control.id).help isn't in Localizable.xcstrings")
        }
    }

    private func keys(catalog: String) throws -> Set<String> {
        let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: repository.appendingPathComponent("App/\(catalog).xcstrings"))
        return Set(try JSONDecoder().decode(Catalog.self, from: data).strings.keys)
    }
}
