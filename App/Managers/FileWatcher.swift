//
//  FileWatcher.swift
//  Adept
//
//  Created on 12/17/26.
//

import CoreServices
import Foundation

/// Watches files and folders for changes (FSEvents), calling `changed` on the main actor once
/// things settle: a burst of saves (a git checkout, say) is one call.
final class FileWatcher {
    private var stream: FSEventStreamRef?
    private let changed: @MainActor () -> Void

    /// - Parameter latency: how long changes are gathered before `changed` is called.
    init(paths: [URL], latency: Double = 1.0, changed: @escaping @MainActor () -> Void) {
        self.changed = changed

        guard !paths.isEmpty else {
            return
        }

        var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
                                           retain: nil, release: nil, copyDescription: nil)
        let callback: FSEventStreamCallback = { stream, info, count, paths, flags, ids in
            guard let info else {
                return
            }

            // The stream delivers on the main queue (set below). The watcher is passed as its
            // address, which can cross into the main actor; it's alive while its stream is.
            let address = UInt(bitPattern: info)

            MainActor.assumeIsolated {
                guard let pointer = UnsafeMutableRawPointer(bitPattern: address) else {
                    return
                }

                Unmanaged<FileWatcher>.fromOpaque(pointer).takeUnretainedValue().changed()
            }
        }

        // A file is watched through its folder; FSEvents reports changes under a path.
        let watched = Array(Set(paths.map { url in
            var isFolder: ObjCBool = false
            let exists = FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder)
            return exists && isFolder.boolValue ? url.path : url.deletingLastPathComponent().path
        }))

        self.stream = FSEventStreamCreate(nil, callback, &context, watched as CFArray,
                                          FSEventStreamEventId(kFSEventStreamEventIdSinceNow), latency,
                                          FSEventStreamCreateFlags(kFSEventStreamCreateFlagNoDefer))

        if let stream = self.stream {
            FSEventStreamSetDispatchQueue(stream, DispatchQueue.main)
            FSEventStreamStart(stream)
        }
    }

    deinit {
        if let stream = self.stream {
            FSEventStreamStop(stream)
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
        }
    }
}
