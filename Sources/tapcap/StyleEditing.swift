//
//  StyleEditing.swift
//  TapCap
//
//  Created on 12/22/26.
//

import TapCapCore
import Foundation

/// Changes a project's style, outputs, status bar, and click track: what `tapcap style` and the MCP server's `change_style` both do.
struct StyleEditing {
    var style = StyleChange()

    /// The extra videos to make, by name, replacing the ones there are; nil leaves them.
    var outputs: [String]?

    /// Whether takes are recorded with a clean status bar; nil leaves it.
    var statusBar: Bool?

    /// Whether combined videos have a click on each beat; nil leaves it.
    var clickTrack: Bool?

    /// Changes the project file, if there's anything to change.
    ///
    /// - Returns: the file, as it is now.
    func run(file argument: String?, output: Output) throws -> TapCapFile {
        let changes = !self.style.isEmpty || self.outputs != nil || self.statusBar != nil || self.clickTrack != nil
        var file = try Choosing.tapCapFile(argument: argument, create: changes, output: output)

        if changes {
            file.settings.style = try self.style.applied(to: file.settings.style, customPresets: PresetManager().presets())

            if let outputs = self.outputs {
                file.settings.outputs = VideoOutput.sorted(outputs: try outputs.map(Self.videoOutput))
            }

            file.settings.overrideStatusBar = self.statusBar ?? file.settings.overrideStatusBar
            file.settings.clickTrack = self.clickTrack ?? file.settings.clickTrack
            try file.validate()
            try file.save()
            Choosing.remember(file: file)
        }

        return file
    }

    /// Describes a project's style, outputs, status bar, and click track.
    static func summary(file: TapCapFile) -> String {
        let outputs = file.settings.outputs.map(\.rawValue).joined(separator: ", ")
        return """
        \(file.url.path)
        Style: \(file.settings.style.summary(customPresets: PresetManager().presets()))
        Extra videos: \(outputs.isEmpty ? "none" : outputs)
        Clean status bar: \(file.settings.overrideStatusBar ? "on" : "off")
        Click track: \(file.settings.clickTrack ? "on" : "off")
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

    static func videoOutput(name: String) throws -> VideoOutput {
        guard let output = VideoOutput(rawValue: name) else {
            throw CLIError.unknownOutput(name)
        }

        return output
    }
}
