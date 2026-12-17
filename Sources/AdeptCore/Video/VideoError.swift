//
//  VideoError.swift
//  Adept
//
//  Created on 12/17/26.
//

import Foundation

public enum VideoError: Error, CustomStringConvertible {
    case noVideoTrack(URL)
    case cantAddInput(URL)
    case noPixelBuffer
    case writeFailed(URL, Error?)
    case readFailed(URL, Error?)

    public var description: String {
        switch self {
        case .noVideoTrack(let url):
            return "\(url.path) has no video track."

        case .cantAddInput(let url):
            return "Couldn't set up writing \(url.path)."

        case .noPixelBuffer:
            return "Couldn't get a frame buffer to draw into."

        case .writeFailed(let url, let error):
            return "Writing \(url.path) failed: \(error?.localizedDescription ?? "unknown error")."

        case .readFailed(let url, let error):
            return "Reading \(url.path) failed: \(error?.localizedDescription ?? "unknown error")."
        }
    }
}
