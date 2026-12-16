//
//  Upgrades.swift
//  Adept
//
//  Created on 12/16/26.
//

/// Brings settings written by an older Adept up to the current format, so renaming or moving a
/// setting never makes an Adept file or a take unreadable. Each format change that renames or
/// moves something gets a step here. Adding a setting needs no step: missing settings get their
/// defaults.
enum Upgrades {

    /// Settings (an Adept file, or a copy saved with a take) in their JSON form, upgraded from
    /// the format in their "adept" key (1 if it's missing) to the current one.
    static func upgrade(settings: [String: Any]) -> [String: Any] {
        let version = settings["adept"] as? Int ?? 1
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

        // Before format 3 was released, Neon was briefly saved as "style.light".
        if version < 3, var style = upgraded["style"] as? [String: Any], let light = style["light"] {
            if style["neon"] == nil {
                style["neon"] = light
            }

            style["light"] = nil
            upgraded["style"] = style
        }

        upgraded["adept"] = max(version, AdeptFile.formatVersion)
        return upgraded
    }
}
