//
//  URL+Argument.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

extension URL {

    /// A path as typed on the command line: "~" and relative paths work, even when the shell didn't
    /// expand them.
    init(argument: String) {
        self = URL(fileURLWithPath: NSString(string: argument).expandingTildeInPath).standardizedFileURL
    }
}
