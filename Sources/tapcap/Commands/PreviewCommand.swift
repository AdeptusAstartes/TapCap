//
//  PreviewCommand.swift
//  TapCap
//
//  Created on 12/20/26.
//

import TapCapCore
import ArgumentParser
import Foundation

/// Renders a style preview as a video, like the app's Touch Preview: the showcase clips in the README and the
/// docs come from it (Scripts/make-showcase.sh). Hidden: a tool for making those, not a feature.
struct PreviewCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "preview",
        abstract: "Render a style preview as a video, or list the styles and presets.",
        shouldDisplay: false
    )

    @Option(help: "The style: ring, disc, or fire.")
    var style: String?

    @Option(help: "The preset, by name. Defaults to the style's own look.")
    var preset: String?

    @Option(help: "An effect to turn on, such as neon; repeat for more.")
    var effect: [String] = []

    @Option(help: "A gesture to show, in order: tap, longPress, or swipe; repeat for more. Defaults to a tap, then a swipe.")
    var gesture: [String] = []

    @Option(help: "Where to write the video (.mp4).")
    var output: String?

    @Option(help: "Where to write a still of the first gesture at its fullest (.png), for where videos don't play.")
    var still: String?

    @Flag(help: "List each style and its presets, one per line, instead of rendering.")
    var list = false

    func run() async throws {
        let output = Output(json: false)

        try await perform(output: output) {
            if self.list {
                for kind in IndicatorKind.allCases {
                    for preset in TouchStyle.presets(kind: kind) {
                        output.say(text: "\(kind.rawValue)\t\(preset.name)")
                    }
                }

                return
            }

            guard let name = self.style, let kind = IndicatorKind(rawValue: name) else {
                throw ValidationError("Give --style: \(IndicatorKind.allCases.map(\.rawValue).joined(separator: ", ")).")
            }

            guard let path = self.output else {
                throw ValidationError("Give --output, the video to write.")
            }

            let style = try self.makeStyle(kind: kind)
            let gestures = try self.gestures()
            try await PreviewVideoWriter.write(style: style, gestures: gestures, to: URL(fileURLWithPath: path),
                                               still: self.still.map { still in
                                                   return URL(fileURLWithPath: still)
                                               },
                                               renderer: try TouchRenderer())
            output.say(text: "Wrote \(path)")
        }
    }

    /// The preset's look, with the effects turned on (tuned for the preset).
    private func makeStyle(kind: IndicatorKind) throws -> TouchStyle {
        let presets = TouchStyle.presets(kind: kind)
        let preset = try self.preset.map { name in
            guard let found = presets.first(where: { candidate in
                return candidate.name.caseInsensitiveCompare(name) == .orderedSame
            }) else {
                throw ValidationError("\(kind.rawValue) has no preset \(name). Its presets: \(presets.map(\.name).joined(separator: ", ")).")
            }

            return found
        } ?? TouchStyle.tuned(kind: kind).preset

        var style = preset.map { preset in
            return preset.applied(keeping: preset.style)
        } ?? TouchStyle.tuned(kind: kind)

        for name in self.effect {
            guard let effect = Effect(rawValue: name) else {
                throw ValidationError("No effect \(name). The effects: \(Effect.allCases.map(\.rawValue).joined(separator: ", ")).")
            }

            guard effect.type.styles.contains(kind) else {
                throw ValidationError("\(kind.rawValue) doesn't offer \(name).")
            }

            style = style.turning(effect: effect, on: true)
        }

        return style
    }

    private func gestures() throws -> [PreviewGesture] {
        if self.gesture.isEmpty {
            return [.tap, .swipe]
        }

        return try self.gesture.map { name in
            guard let gesture = PreviewGesture(rawValue: name) else {
                throw ValidationError("No gesture \(name): tap, longPress, or swipe.")
            }

            return gesture
        }
    }
}
