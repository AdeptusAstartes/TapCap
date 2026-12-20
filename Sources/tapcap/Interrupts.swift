//
//  Interrupts.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

/// Catches Ctrl-C (SIGINT) so a take can stop cleanly instead of the process dying.
final class Interrupts: @unchecked Sendable {
    private let source: DispatchSourceSignal

    init(handler: @escaping @Sendable () -> Void) {
        signal(SIGINT, SIG_IGN)
        self.source = DispatchSource.makeSignalSource(signal: SIGINT, queue: .global())
        self.source.setEventHandler {
            handler()
        }
        self.source.resume()
    }

    func cancel() {
        self.source.cancel()
        signal(SIGINT, SIG_DFL)
    }
}
