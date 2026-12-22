//
//  Upgrades.swift
//  TapCap
//
//  Created on 12/16/26.
//

/// Brings settings written by an older TapCap up to the current format, so renaming or moving a
/// setting never makes a TapCap file or a take unreadable. Each format change that renames or
/// moves something gets a step here. Adding a setting needs no step: missing settings get their
/// defaults.
enum Upgrades {

    /// Settings (a TapCap file, or a copy saved with a take) in their JSON form, upgraded from
    /// the format in their "tapcap" key (1 if it's missing) to the current one.
    static func upgrade(settings: [String: Any]) -> [String: Any] {
        let version = settings["tapcap"] as? Int ?? 1
        var upgraded = settings

        // Format 2: "style.size" became "style.touchSize": it's the touch's own size, and
        // effects can reach beyond it.
        if version < 2, var style = upgraded["style"] as? [String: Any], let size = style["size"] {
            if style["touchSize"] == nil {
                style["touchSize"] = size
            }

            style["size"] = nil
            upgraded["style"] = style
        }

        // Format 3: "style.ripple" became "style.pulse": Ripple is now the water effect, which
        // distorts the app's pixels, so the ring that spreads out from a tap got its own name.
        if version < 3, var style = upgraded["style"] as? [String: Any], let ripple = style["ripple"] {
            if style["pulse"] == nil {
                style["pulse"] = ripple
            }

            style["ripple"] = nil
            upgraded["style"] = style
        }

        // Before format 3 was released, Neon was briefly saved as "style.light" (format 4 then
        // moves it under "style.effects").
        if version < 3, var style = upgraded["style"] as? [String: Any], let light = style["light"] {
            if style["neon"] == nil {
                style["neon"] = light
            }

            style["light"] = nil
            upgraded["style"] = style
        }

        // Format 4: effects moved under "style.effects", and each style's own settings from
        // "style.settings" to their own group ("style.halo.width" was "style.settings.haloWidth").
        if version < 4, var style = upgraded["style"] as? [String: Any] {
            var effects = style["effects"] as? [String: Any] ?? [:]

            for effect in ["neon", "plasma", "radiant", "prism", "sparks", "charge", "glint", "ripple", "glass", "dent", "shockwave", "smear", "glitch"] {
                if let settings = style[effect] {
                    effects[effect] = effects[effect] ?? settings
                    style[effect] = nil
                }
            }

            // Frost was briefly an effect before format 4 was released.
            style["frost"] = nil
            style["effects"] = effects

            if let settings = style["settings"] as? [String: Any] {
                let moves: [(old: String, group: String, key: String)] = [
                    ("haloWidth", "halo", "width"), ("haloSoftness", "halo", "softness"),
                    ("sonarRings", "sonar", "rings"), ("sonarInterval", "sonar", "interval"),
                    ("sonarGrowth", "sonar", "growth"), ("sonarLength", "sonar", "length"),
                    ("burstStart", "ringBurst", "start"), ("burstEnd", "ringBurst", "end"),
                    ("burstHoleSpeed", "ringBurst", "holeSpeed"), ("burstLength", "ringBurst", "length"),
                    ("fireMode", "fire", "mode"), ("fireTravel", "fire", "travel"), ("fireReach", "fire", "reach"),
                    ("fireTrail", "fire", "trail"), ("fireDwell", "fire", "dwell"), ("fireBurnout", "fire", "burnout")
                ]

                for move in moves {
                    guard let value = settings[move.old] else {
                        continue
                    }

                    var group = style[move.group] as? [String: Any] ?? [:]
                    group[move.key] = group[move.key] ?? value
                    style[move.group] = group
                }

                style["settings"] = nil
            }

            upgraded["style"] = style
        }

        // Format 6: the Ring Burst style became presets of Ring, its settings "style.ring".
        if version < 6, var style = upgraded["style"] as? [String: Any], let settings = style["ringBurst"] {
            var ring = settings as? [String: Any] ?? [:]

            if style["indicator"] as? String == "ringBurst" {
                style["indicator"] = "ring"
                ring["opens"] = true
            }

            style["ring"] = style["ring"] ?? ring
            style["ringBurst"] = nil
            upgraded["style"] = style
        }

        // Format 7: Halo became Disc, a solid shape with only a softness, which now spans the whole fade.
        // A disc has no band of light, so it's as bright as the brighter of the two.
        if version < 7, var style = upgraded["style"] as? [String: Any], let halo = style["halo"] as? [String: Any] {
            if style["indicator"] as? String == "halo" {
                style["indicator"] = "disc"
                style["fillOpacity"] = max(style["fillOpacity"] as? Double ?? 0, style["outlineOpacity"] as? Double ?? 0)
            }

            if style["disc"] == nil, let softness = halo["softness"] as? Double {
                style["disc"] = ["softness": min(softness * 2, 1)]
            }

            style["halo"] = nil
            upgraded["style"] = style
        }

        // Format 8: Sonar became presets of Ring, whose settings are now grouped by how the ring moves.
        if version < 8, var style = upgraded["style"] as? [String: Any] {
            var ring = style["ring"] as? [String: Any] ?? [:]
            var opening: [String: Any] = [:]

            for key in ["start", "end", "holeSpeed", "length"] {
                opening[key] = ring.removeValue(forKey: key)
            }

            if !opening.isEmpty {
                ring["opening"] = opening
            }

            if ring.removeValue(forKey: "opens") as? Bool == true {
                ring["motion"] = "opens"
            }

            if var echoes = style.removeValue(forKey: "sonar") as? [String: Any] {
                if let rings = echoes.removeValue(forKey: "rings") {
                    echoes["count"] = rings
                }

                ring["echoes"] = echoes
            }

            if style["indicator"] as? String == "sonar" {
                style["indicator"] = "ring"
                ring["motion"] = "echoes"
            }

            style["ring"] = ring.isEmpty ? nil : ring
            upgraded["style"] = style
        }

        upgraded["tapcap"] = max(version, TapCapFile.formatVersion)
        return upgraded
    }
}
