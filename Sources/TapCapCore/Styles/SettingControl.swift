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

    public var title: String
    public var value: Value

    /// The styles it's shown for; nil for every style that offers its effect.
    public var styles: Set<IndicatorKind>?

    public static func number(title: String, _ keyPath: WritableKeyPath<TouchStyle, Double>, range: ClosedRange<Double>, unit: String? = nil,
                              styles: Set<IndicatorKind>? = nil) -> SettingControl {
        return SettingControl(title: title, value: .number(keyPath, range: range, unit: unit), styles: styles)
    }

    public static func count(title: String, _ keyPath: WritableKeyPath<TouchStyle, Int>, range: ClosedRange<Int>) -> SettingControl {
        return SettingControl(title: title, value: .count(keyPath, range: range), styles: nil)
    }

    /// Whether it's shown for a style.
    public func applies(to kind: IndicatorKind) -> Bool {
        return self.styles?.contains(kind) ?? true
    }
}
