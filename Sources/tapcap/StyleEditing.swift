//
//  StyleEditing.swift
//  TapCap
//
//  Created on 12/22/26.
//

import TapCapCore
import Foundation

/// Changes a project's style and outputs: what `tapcap style` and the MCP server's `change_style` both do.
struct StyleEditing {
    var style = StyleChange()

    /// The extra videos to make, by name, replacing the ones there are; nil leaves them.
    var outputs: [String]?

    /// Changes the project file, if there's anything to change, and describes how it is now.
    func run(file argument: String?, output: Output) throws -> String {
        let customPresets = PresetManager().presets()
        let changes = !self.style.isEmpty || self.outputs != nil
        var file = try Choosing.tapCapFile(argument: argument, create: changes, output: output)

        if changes {
            file.settings.style = try self.style.applied(to: file.settings.style, customPresets: customPresets)

            if let outputs = self.outputs {
                file.settings.outputs = VideoOutput.sorted(outputs: try outputs.map(Self.videoOutput))
            }

            try file.validate()
            try file.save()
            Choosing.remember(file: file)
        }

        let outputs = file.settings.outputs.map(\.rawValue).joined(separator: ", ")
        return """
        \(file.url.path)
        Style: \(file.settings.style.summary(customPresets: customPresets))
        Extra videos: \(outputs.isEmpty ? "none" : outputs)
        """
    }

    /// Every preset and effect, by the names `StyleChange` takes.
    static func choices() -> String {
        let builtIn = IndicatorKind.allCases.map { kind in
            let presets = TouchStyle.presets(kind: kind).map(\.id).joined(separator: ", ")
            let offered = Effect.offered(by: kind)
            let lighting = offered.filter { effect in
                return !effect.isDistortion
            }.map(\.rawValue).joined(separator: ", ")
            let distortions = offered.filter(\.isDistortion).map(\.rawValue).joined(separator: ", ")

            return """
            \(kind.title)
              Presets: \(presets)
              Lighting effects: \(lighting.isEmpty ? "none" : lighting)
              Distortion effects, one at a time: \(distortions.isEmpty ? "none" : distortions)
            """
        }
        let saved = PresetManager().presets().map(StyleChange.id).joined(separator: ", ")
        return (builtIn + ["Saved presets: \(saved.isEmpty ? "none" : saved)"]).joined(separator: "\n")
    }

    private static func videoOutput(name: String) throws -> VideoOutput {
        guard let output = VideoOutput(rawValue: name) else {
            throw CLIError.unknownOutput(name)
        }

        return output
    }
}
