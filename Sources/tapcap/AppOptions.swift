//
//  AppOptions.swift
//  TapCap
//
//  Created on 12/17/26.
//

import ArgumentParser

/// Options every command has. Only the app uses them.
struct AppOptions: ParsableArguments {

    /// One JSON object per line, for the Mac app.
    @Flag(help: .hidden)
    var json = false
}
