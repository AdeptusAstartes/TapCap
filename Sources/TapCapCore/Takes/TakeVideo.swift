//
//  TakeVideo.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

/// A take's videos.
public enum TakeVideo: String, CaseIterable, Sendable {

    /// The simulator recording, untouched.
    case recording

    /// The touches alone, on transparency (ProRes 4444 with alpha), to lay over the recording in
    /// a video editor.
    case touchOverlay

    /// The recording with the touches drawn in.
    case combined

    public var title: String {
        switch self {
        case .recording:
            return "Recording"

        case .touchOverlay:
            return "Touch Overlay"

        case .combined:
            return "Combined"
        }
    }

    public var fileName: String {
        switch self {
        case .recording:
            return "recording.mov"

        case .touchOverlay:
            return "touch-overlay.mov"

        case .combined:
            return "combined.mp4"
        }
    }

    /// The name the file had in take format 1, if it was different.
    var formatOneFileName: String? {
        switch self {
        case .recording:
            return nil

        case .touchOverlay:
            return "touches.mov"

        case .combined:
            return "preview.mp4"
        }
    }
}
