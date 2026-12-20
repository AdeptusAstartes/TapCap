//
//  TouchLogInstaller.swift
//  TapCap
//
//  Created on 12/16/26.
//

#if DEBUG
import SwiftUI
import UIKit

/// Ground truth for TapCap's touch sources: in debug builds, logs every touch the app receives to the unified log
/// (subsystem `com.example.gestures`, category `Touches`), one line per touch per phase:
///
///     touch phase=began id=1 x=201.0 y=437.3 portraitX=201.0 portraitY=437.3 uptime=12345.678901 wall=1797464860.075123 orientation=portrait
///
/// `x`/`y` are in the window's points (they turn with the interface in landscape); `portraitX`/`portraitY` are in the
/// screen's fixed, portrait points. `uptime` is `UITouch.timestamp` (seconds since boot); `wall` is the same moment
/// on the wall clock. Stream it with:
///
///     xcrun simctl spawn booted log stream --level debug --predicate 'subsystem == "com.example.gestures"'
struct TouchLogInstaller: UIViewRepresentable {
    func makeUIView(context: Context) -> TouchLogInstallerView {
        TouchLogInstallerView()
    }

    func updateUIView(_ uiView: TouchLogInstallerView, context: Context) {
    }
}

/// Adds the logging recognizer to whichever window it lands in.
final class TouchLogInstallerView: UIView {
    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard let window = self.window else {
            return
        }

        let alreadyInstalled = window.gestureRecognizers?.contains { recognizer in
            recognizer is TouchLogRecognizer
        } ?? false
        if !alreadyInstalled {
            window.addGestureRecognizer(TouchLogRecognizer())
        }
    }
}
#endif
