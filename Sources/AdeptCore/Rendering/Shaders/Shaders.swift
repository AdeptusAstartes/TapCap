//
//  Shaders.swift
//  Adept
//
//  Created on 12/15/26.
//

/// Adept's Metal shaders, as source compiled at run time, so the `adept` binary needs no
/// resource bundle next to it (SwiftPM puts compiled .metal files in a bundle, which a CLI
/// can't carry easily).
///
/// Each part lives in its own file, and they're joined in this order, since Metal, like C, needs
/// things declared before they're used:
/// - `layouts` (ShaderLayouts.swift): the data each draw sends to the GPU, matching the Swift
///   structs byte for byte.
/// - `light` (LightShaders.swift): the lighting effects (Neon's tubes of light and bloom,
///   Radiant, Plasma, Prism) as functions the shapes call.
/// - `shapes` (ShapeShaders.swift): discs, rings and lines for every style but Fire.
/// - `lenses` (LensShaders.swift): the distortion effects (Ripple, Glass, Dent, Shockwave,
///   Smear, Glitch), which redraw the footage under the touch.
/// - `fire` (FireShaders.swift): rings of fire and their swipe trails.
enum Shaders {
    static var source: String {
        return [Self.layouts, Self.light, Self.shapes, Self.lenses, Self.fire].joined(separator: "\n")
    }
}
