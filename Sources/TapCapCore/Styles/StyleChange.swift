//
//  StyleChange.swift
//  TapCap
//
//  Created on 12/22/26.
//

import Foundation

public enum StyleChangeError: Error, CustomStringConvertible {
    case unknownPreset(String, known: [String])
    case sharedPresetName(String, ids: [String])
    case badColor(String)
    case badSize(Double)
    case unknownEffect(String)
    case effectNotOffered(Effect, IndicatorKind)
    case manyDistortions([Effect])

    public var description: String {
        switch self {
        case .unknownPreset(let name, let known):
            return "There's no preset \"\(name)\". The presets: \(known.joined(separator: ", "))."

        case .sharedPresetName(let name, let ids):
            return "More than one preset is named \"\(name)\". Use one of these: \(ids.joined(separator: ", "))."

        case .badColor(let color):
            return "\"\(color)\" isn't a color. It should be like \"#FF8800\", or \"#FF880080\" for half opaque."

        case .badSize(let size):
            return "The size \(size.formatted()) is out of range. It should be \(Int(StyleChange.sizes.lowerBound)) to \(Int(StyleChange.sizes.upperBound)) video pixels."

        case .unknownEffect(let name):
            return "There's no effect \"\(name)\". The effects: \(Effect.allCases.map(\.rawValue).joined(separator: ", "))."

        case .effectNotOffered(let effect, let kind):
            return "\(kind.title) doesn't offer \(effect.rawValue). Its effects: \(StyleChange.names(of: Effect.offered(by: kind)))."

        case .manyDistortions(let effects):
            return "Only one distortion can be on at a time, not \(StyleChange.names(of: effects))."
        }
    }
}

/// A change to a style asked for by name, from the command line or an agent (`tapcap style`, `tapcap mcp`).
/// What's nil stays as it is.
public struct StyleChange: Equatable, Sendable {

    /// The sizes the app's slider offers, in video pixels.
    public static let sizes = 30.0...200.0

    /// A preset's ID ("ring.Filled", or "saved.My Pop" for one the person saved), or its name if no other has it.
    public var preset: String?

    /// "#RRGGBB" or "#RRGGBBAA".
    public var color: String?
    public var size: Double?

    /// The effects to have on, by name. Any others are turned off, so an empty list turns off all of them.
    public var effects: [String]?

    public var isEmpty: Bool {
        return self == StyleChange()
    }

    public init(preset: String? = nil, color: String? = nil, size: Double? = nil, effects: [String]? = nil) {
        self.preset = preset
        self.color = color
        self.size = size
        self.effects = effects
    }

    /// The ID of a preset the person saved.
    public static func id(of preset: CustomPreset) -> String {
        return "saved.\(preset.name)"
    }

    static func names(of effects: [Effect]) -> String {
        return effects.isEmpty ? "none" : effects.map(\.rawValue).joined(separator: ", ")
    }

    /// A style with the change made. As in the app, a built-in preset keeps the style's color, size, and effects,
    /// and one the person saved brings its own.
    public func applied(to style: TouchStyle, customPresets: [CustomPreset]) throws -> TouchStyle {
        var style = try self.preset.map { name in
            return try Self.picking(preset: name, for: style, customPresets: customPresets)
        } ?? style

        if let color = self.color {
            guard let rgb = RGBColor(hex: color) else {
                throw StyleChangeError.badColor(color)
            }

            style.color = rgb.hex
        }

        if let size = self.size {
            guard Self.sizes.contains(size) else {
                throw StyleChangeError.badSize(size)
            }

            style.touchSize = size
        }

        if let effects = self.effects {
            style = try Self.turningOn(effects: effects, in: style, customPresets: customPresets)
        }

        return style
    }

    private static func picking(preset name: String, for style: TouchStyle, customPresets: [CustomPreset]) throws -> TouchStyle {
        let builtIn = IndicatorKind.allCases.flatMap { kind in
            return TouchStyle.presets(kind: kind)
        }

        // Each preset's ID, its name, and the style with it picked.
        let choices = builtIn.map { preset in
            return (id: preset.id, name: preset.name, style: preset.applied(keeping: style))
        } + customPresets.map { preset in
            return (id: self.id(of: preset), name: preset.name, style: preset.style)
        }

        func isSame(first: String, second: String) -> Bool {
            return first.caseInsensitiveCompare(second) == .orderedSame
        }

        if let choice = choices.first(where: { choice in
            return isSame(first: choice.id, second: name)
        }) {
            return choice.style
        }

        let named = choices.filter { choice in
            return isSame(first: choice.name, second: name)
        }

        guard let choice = named.first else {
            throw StyleChangeError.unknownPreset(name, known: choices.map(\.id))
        }

        if named.count > 1 {
            throw StyleChangeError.sharedPresetName(name, ids: named.map(\.id))
        }

        return choice.style
    }

    private static func turningOn(effects names: [String], in style: TouchStyle, customPresets: [CustomPreset]) throws -> TouchStyle {
        let effects = try names.map { name in
            guard let effect = Effect(rawValue: name.lowercased()) else {
                throw StyleChangeError.unknownEffect(name)
            }

            guard Effect.offered(by: style.indicator).contains(effect) else {
                throw StyleChangeError.effectNotOffered(effect, style.indicator)
            }

            return effect
        }

        let distortions = Set(effects.filter(\.isDistortion))

        if distortions.count > 1 {
            throw StyleChangeError.manyDistortions(Effect.allCases.filter(distortions.contains))
        }

        // The person's own preset can tune an effect its own way.
        let tuning = customPresets.first { preset in
            return preset.id == style.customPresetID
        }?.effects

        return Effect.allCases.reduce(style) { changed, effect in
            return changed.turning(effect: effect, on: effects.contains(effect), tuning: tuning)
        }
    }
}

extension TouchStyle {

    /// The style in a line, by the names `StyleChange` takes.
    public func summary(customPresets: [CustomPreset]) -> String {
        let custom = customPresets.first { preset in
            return preset.id == self.customPresetID
        }
        let preset = custom.map(StyleChange.id) ?? self.startingPreset?.id ?? self.indicator.rawValue
        let isChanged = custom.map { preset in
            return !preset.matches(style: self)
        } ?? (self.preset == nil)
        let on = Effect.allCases.filter { effect in
            return self.isOn(effect: effect)
        }

        return "preset \(preset)\(isChanged ? " (changed)" : ""), color \(self.usesColor ? self.color : "its own"), "
            + "size \(self.touchSize.formatted()), effects: \(StyleChange.names(of: on))"
    }
}
