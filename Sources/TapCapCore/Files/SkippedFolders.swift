//
//  SkippedFolders.swift
//  TapCap
//
//  Created on 12/17/26.
//

/// Folders that hold other people's code or build products, never a project's own flows and tests. They can
/// be huge, so looking for projects skips them.
enum SkippedFolders {
    static let names: Set<String> = [".git", "Pods", "DerivedData", "build", "node_modules", "Carthage"]
}
