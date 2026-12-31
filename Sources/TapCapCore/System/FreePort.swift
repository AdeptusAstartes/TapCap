//
//  FreePort.swift
//  TapCap
//
//  Created on 12/29/26.
//

import Foundation

/// Finds a port on this Mac that nothing is using.
enum FreePort {

    /// A port that's free now, or nil if there's none to be had. It isn't held, so use it right away.
    static func find() -> Int? {
        let descriptor = socket(AF_INET, SOCK_STREAM, 0)

        guard descriptor >= 0 else {
            return nil
        }

        defer {
            close(descriptor)
        }

        // Port 0 asks for any that's free.
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)

        let result = withUnsafeMutablePointer(to: &address) { pointer in
            return pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { generic in
                guard bind(descriptor, generic, length) == 0 else {
                    return Int32(-1)
                }

                // Which one it was.
                return getsockname(descriptor, generic, &length)
            }
        }

        return result == 0 ? Int(UInt16(bigEndian: address.sin_port)) : nil
    }
}
