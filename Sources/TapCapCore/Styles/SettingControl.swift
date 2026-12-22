//
//  SettingControl.swift
//  TapCap
//
//  Created on 12/16/26.
//

/// One setting a style or effect shows in the editor's Advanced panel: a title, where the value
/// lives in the style, and its range. Styles and effects list their own, so the editor needs no
/// code of its own for each one.
public struct SettingControl {

    public enum Value {

        /// A slider, with an optional unit after its number ("s", "×", "°", "px").
        case number(WritableKeyPath<TouchStyle, Double>, range: ClosedRange<Double>, unit: String?)

        /// A stepper, for counts.
        case count(WritableKeyPath<TouchStyle, Int>, range: ClosedRange<Int>)
    }

    /// Names the setting ("fire.travel"). The app explains what it does with the text under
    /// "setting.<id>.help" in `App/Localizable.xcstrings`.
    public var id: String
    public var title: String
    public var value: Value

    /// Whether a style shows it; nil if every style that offers its effect does.
    public var isShown: ((TouchStyle) -> Bool)?

    public static func number(id: String, title: String, _ keyPath: WritableKeyPath<TouchStyle, Double>, range: ClosedRange<Double>, unit: String? = nil,
                              when isShown: ((TouchStyle) -> Bool)? = nil) -> SettingControl {
        return SettingControl(id: id, title: title, value: .number(keyPath, range: range, unit: unit), isShown: isShown)
    }

    public static func count(id: String, title: String, _ keyPath: WritableKeyPath<TouchStyle, Int>, range: ClosedRange<Int>) -> SettingControl {
        return SettingControl(id: id, title: title, value: .count(keyPath, range: range), isShown: nil)
    }

    /// Whether it's shown for a style.
    public func applies(to style: TouchStyle) -> Bool {
        return self.isShown?(style) ?? true
    }
}
