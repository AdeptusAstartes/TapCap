//
//  Shaders.swift
//  TapCap
//
//  Created on 12/15/26.
//

/// TapCap's Metal shaders, as source compiled at run time, so the `tapcap` binary needs no
/// resource bundle next to it (SwiftPM puts compiled .metal files in a bundle, which a CLI
/// can't carry easily).
///
/// The parts are joined in this order, since Metal, like C, needs things declared before they're
/// used:
/// - `layouts` (ShaderLayouts.swift): the data shapes and fire send to the GPU, matching the
///   Swift structs byte for byte.
/// - Each lighting effect's own code (`TouchEffect.shaderSource`, in its file), which the shapes
///   call.
/// - `shapes` (ShapeShaders.swift): discs, rings, and lines, flat or lit.
/// - `lenses` (LensShaders.swift): what every distortion shares.
/// - Each distortion's own code: its draw struct and its pipeline's functions.
/// - `fire` (FireShaders.swift): rings of fire and their swipe trails.
enum Shaders {
    static var source: String {
        let lighting = Effect.allCases.filter { effect in
            return !effect.isDistortion
        }.map { effect in
            return effect.type.shaderSource
        }

        let distortions = Effect.allCases.filter { effect in
            return effect.isDistortion
        }.map { effect in
            return effect.type.shaderSource
        }

        return ([Self.layouts] + lighting + [Self.shapes, Self.lenses] + distortions + [Self.fire]).joined(separator: "\n")
    }
}
