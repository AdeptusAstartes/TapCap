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

        upgraded["adept"] = max(version, AdeptFile.formatVersion)
        return upgraded
    }
}
