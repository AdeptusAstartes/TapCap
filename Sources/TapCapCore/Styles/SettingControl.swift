//
//  SettingControl.swift
//  TapCap
//
//  Created on 12/16/26.
//

/// One setting in the editor's Advanced panel: its name, which kind of control it gets, where its value lives in
/// the style, and its range. The app has a view for each kind, and knows nothing about any one setting.
public struct SettingControl: Sendable {

    public enum Kind: Sendable {

        /// A slider, with an optional unit after its number ("s", "×", "°", "px").
        case slider(WritableKeyPath<TouchStyle, Double> & Sendable, range: ClosedRange<Double>, unit: String?)

        /// A stepper, for counts.
        case stepper(WritableKeyPath<TouchStyle, Int> & Sendable, range: ClosedRange<Int>)

        /// A switch.
        case toggle(WritableKeyPath<TouchStyle, Bool> & Sendable)

        /// A menu of the kinds of trail.
        case trailMenu(WritableKeyPath<TouchStyle, TrailKind> & Sendable)
    }

    /// Names the setting ("fire.travel"). The app explains what it does with the text under
    /// "setting.<id>.help" in `App/Localizable.xcstrings`.
    public var id: String
    public var title: String
    public var kind: Kind

    /// For a setting that only matters sometimes (Bounce, when Spring is on): whether to show it now.
    public var isShown: (@Sendable (TouchStyle) -> Bool)?

    public static func slider(id: String, title: String, _ keyPath: WritableKeyPath<TouchStyle, Double> & Sendable, range: ClosedRange<Double>,
                              unit: String? = nil, when isShown: (@Sendable (TouchStyle) -> Bool)? = nil) -> SettingControl {
        return SettingControl(id: id, title: title, kind: .slider(keyPath, range: range, unit: unit), isShown: isShown)
    }

    public static func stepper(id: String, title: String, _ keyPath: WritableKeyPath<TouchStyle, Int> & Sendable, range: ClosedRange<Int>,
                               when isShown: (@Sendable (TouchStyle) -> Bool)? = nil) -> SettingControl {
        return SettingControl(id: id, title: title, kind: .stepper(keyPath, range: range), isShown: isShown)
    }

    public static func toggle(id: String, title: String, _ keyPath: WritableKeyPath<TouchStyle, Bool> & Sendable) -> SettingControl {
        return SettingControl(id: id, title: title, kind: .toggle(keyPath), isShown: nil)
    }

    public static func trailMenu(id: String, title: String, _ keyPath: WritableKeyPath<TouchStyle, TrailKind> & Sendable) -> SettingControl {
        return SettingControl(id: id, title: title, kind: .trailMenu(keyPath), isShown: nil)
    }

    /// Whether it's shown for a style.
    public func applies(to style: TouchStyle) -> Bool {
        return self.isShown?(style) ?? true
    }
}

/// Settings under one heading in the Advanced panel.
public struct SettingSection: Sendable {
    public var title: String
    public var controls: [SettingControl]
}
