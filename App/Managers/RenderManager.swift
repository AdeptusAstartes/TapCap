//
//  RenderManager.swift
//  TapCap
//
//  Created on 12/15/26.
//

import TapCapCore
import Foundation

/// The GPU renderer, shared by everything in the app. A singleton because there's one GPU and
/// setting it up compiles the shaders.
@MainActor
final class RenderManager {
    static let shared = RenderManager()

    /// Nil if Metal couldn't be set up; `setupError` says why.
    let renderer: TouchRenderer?
    let setupError: String?

    private init() {
        do {
            self.renderer = try TouchRenderer()
            self.setupError = nil
        } catch {
            self.renderer = nil
            self.setupError = String(describing: error)
        }
    }
}
