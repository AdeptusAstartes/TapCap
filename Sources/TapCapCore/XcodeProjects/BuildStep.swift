//
//  BuildStep.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

/// What xcodebuild is doing, in words, from the lines it prints as it starts each task
/// ("SwiftCompile normal arm64 /…/JourneyUITests.swift (in target 'GesturesUITests' …)").
enum BuildStep {

    static func describe(line: String) -> String? {
        guard let space = line.firstIndex(of: " ") else {
            return nil
        }

        let task = line[..<space]
        let target = Self.target(line: line)

        switch task {
        case "SwiftCompile", "CompileC":
            // The file being compiled, if the line names one; otherwise its target.
            let file = line.split(separator: " ").first { word in
                return word.hasSuffix(".swift") || word.hasSuffix(".m") || word.hasSuffix(".c")
            }

            if let file {
                return "Compiling \(URL(fileURLWithPath: String(file)).lastPathComponent)"
            }

            return target.map { name in
                return "Compiling \(name)"
            }

        case "SwiftExplicitDependencyGeneratePcm", "SwiftExplicitDependencyCompileModuleFromInterface":
            return "Preparing system modules"

        case "CompileAssetCatalog", "CompileAssetCatalogVariant":
            return "Compiling assets"

        case "Ld":
            return target.map { name in
                return "Linking \(name)"
            }

        case "CodeSign":
            return target.map { name in
                return "Signing \(name)"
            }

        default:
            return nil
        }
    }

    /// "Gestures" from "(in target 'Gestures' from project 'Gestures')".
    private static func target(line: String) -> String? {
        guard let start = line.range(of: "(in target '") else {
            return nil
        }

        let rest = line[start.upperBound...]
        return rest.firstIndex(of: "'").map { end in
            return String(rest[..<end])
        }
    }
}
