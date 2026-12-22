//
//  Interrupts.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

/// Catches a signal, Ctrl-C (SIGINT) unless told otherwise, so a take can stop cleanly instead of the process dying.
final class Interrupts: @unchecked Sendable {
    private let number: Int32
    private let source: DispatchSourceSignal

    init(signal number: Int32 = SIGINT, handler: @escaping @Sendable () -> Void) {
        self.number = number
        signal(number, SIG_IGN)
        self.source = DispatchSource.makeSignalSource(signal: number, queue: .global())
        self.source.setEventHandler {
            handler()
        }
        self.source.resume()
    }

    func cancel() {
        self.source.cancel()
        signal(self.number, SIG_DFL)
    }
}
