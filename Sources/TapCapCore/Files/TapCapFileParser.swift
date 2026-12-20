//
//  TapCapFileParser.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

/// Reads TapCap files written by people: any setting can be left out, and a mistake is reported by
/// the setting's name ("style.touchSize") rather than as a decoding failure.
enum TapCapFileParser {

    /// The settings in a TapCap file, with `defaults` for the ones it leaves out, and the settings
    /// in it that TapCap doesn't know.
    static func parse(data: Data, url: URL, defaults: TapCapSettings) throws -> (settings: TapCapSettings, unknown: [String]) {
        let object: Any

        do {
            object = try JSONSerialization.jsonObject(with: data)
        } catch {
            throw TapCapFileError.unreadable(url, Self.reason(error: error))
        }

        guard let written = object as? [String: Any] else {
            throw TapCapFileError.unreadable(url, "it should be a JSON object ({ ... }).")
        }

        if let version = written["tapcap"] as? Int, version > TapCapFile.formatVersion {
            throw TapCapFileError.newerFormat(url, version)
        }

        // A file from an older TapCap is upgraded here, and saved in the new format next time.
        let user = Upgrades.upgrade(settings: written)

        // Fill in what the file leaves out by laying it over a full file of defaults, so
        // decoding (synthesized Codable) always sees every setting.
        let complete = try Self.jsonObject(settings: defaults)
        var unknown: [String] = []
        let merged = Self.merge(user: user, over: complete, path: "", unknown: &unknown)

        do {
            let mergedData = try JSONSerialization.data(withJSONObject: merged)
            return (try JSONDecoder().decode(TapCapSettings.self, from: mergedData), unknown)
        } catch let error as DecodingError {
            let (setting, detail) = Self.describe(error: error)
            throw TapCapFileError.badSetting(url, setting, detail)
        }
    }

    private static func jsonObject(settings: TapCapSettings) throws -> [String: Any] {
        let data = try JSONEncoder().encode(settings)
        return (try JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }

    /// Settings saved by an earlier version (in a take's record), upgraded, with any settings
    /// added since filled in from the defaults, so they still decode.
    static func filledIn(settings: [String: Any]) -> [String: Any] {
        let upgraded = Upgrades.upgrade(settings: settings)

        guard let defaults = try? Self.jsonObject(settings: TapCapSettings()) else {
            return upgraded
        }

        var unknown: [String] = []
        return Self.merge(user: upgraded, over: defaults, path: "", unknown: &unknown)
    }

    /// The user's values laid over the defaults, recursively. Keys the defaults don't have are
    /// collected in `unknown`.
    private static func merge(user: [String: Any], over defaults: [String: Any], path: String, unknown: inout [String]) -> [String: Any] {
        var merged = defaults

        for (key, value) in user {
            let keyPath = path.isEmpty ? key : "\(path).\(key)"

            guard let defaultValue = defaults[key] else {
                unknown.append(keyPath)
                continue
            }

            if let userObject = value as? [String: Any], let defaultObject = defaultValue as? [String: Any] {
                merged[key] = Self.merge(user: userObject, over: defaultObject, path: keyPath, unknown: &unknown)
            } else {
                merged[key] = value
            }
        }

        return merged
    }

    private static func describe(error: DecodingError) -> (String, String) {
        switch error {
        case .typeMismatch(let type, let context):
            return (Self.path(context: context), "should be \(Self.typeName(type: type)).")

        case .valueNotFound(let type, let context):
            return (Self.path(context: context), "should be \(Self.typeName(type: type)), not null.")

        case .keyNotFound(let key, let context):
            return (Self.path(context: context, key: key), "is missing.")

        case .dataCorrupted(let context):
            return (Self.path(context: context), "has a value TapCap doesn't know: \(context.debugDescription)")

        @unknown default:
            return ("?", String(describing: error))
        }
    }

    private static func path(context: DecodingError.Context, key: CodingKey? = nil) -> String {
        var keys = context.codingPath

        if let key {
            keys.append(key)
        }

        return keys.map { key in
            return key.intValue.map { index in
                return "[\(index)]"
            } ?? key.stringValue
        }.joined(separator: ".")
    }

    private static func typeName(type: Any.Type) -> String {
        switch type {
        case is Bool.Type:
            return "true or false"

        case is Int.Type:
            return "a whole number"

        case is Double.Type:
            return "a number"

        case is String.Type:
            return "text in quotes"

        default:
            return "a \(type)"
        }
    }

    private static func reason(error: Error) -> String {
        let nsError = error as NSError
        return (nsError.userInfo[NSDebugDescriptionErrorKey] as? String) ?? nsError.localizedDescription
    }
}
