//
//  AboutView.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import SwiftUI

/// The About window: what TapCap is, its version and copyright, and the open source it's built with.
/// The standard About panel shows the same, but can't be made big enough to read the licenses in.
struct AboutView: View {
    static let windowID = "about"

    private static let projectURL = URL(string: "https://github.com/AdeptusAstartes/TapCap")

    /// Always this year's, whenever the app was built.
    private var copyright: String {
        let year = Calendar(identifier: .gregorian).component(.year, from: .now)
        return "Copyright © \(year) Nativity Mobile, LLC"
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 20) {
                Image(nsImage: NSApplication.shared.applicationIconImage)
                    .resizable()
                    .frame(width: 112, height: 112)

                VStack(alignment: .leading, spacing: 6) {
                    Text("TapCap")
                        .font(.largeTitle.weight(.semibold))

                    Text("Version \(TapCapVersion.current)")
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)

                    Text("Touch indicators for iOS Simulator and Android emulator recordings.")

                    if let url = Self.projectURL {
                        Link("TapCap on GitHub", destination: url)
                    }

                    Text(self.copyright)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 0)
            }
            .padding(24)

            Divider()

            CreditsView()
        }
        .frame(minWidth: 560, idealWidth: 640, minHeight: 480, idealHeight: 640)
    }
}

/// `Credits.rtf`: the open source libraries TapCap is built with, and their licenses.
private struct CreditsView: NSViewRepresentable {

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()

        guard let textView = scrollView.documentView as? NSTextView, let path = Bundle.main.path(forResource: "Credits", ofType: "rtf") else {
            return scrollView
        }

        textView.isEditable = false
        textView.textContainerInset = NSSize(width: 20, height: 16)

        // The file's text is black; this makes it readable in dark mode.
        textView.usesAdaptiveColorMappingForDarkAppearance = true
        textView.readRTFD(fromFile: path)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
    }
}

/// The About item in the app's menu.
struct AboutButton: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("About TapCap") {
            self.openWindow(id: AboutView.windowID)
        }
    }
}

#Preview("About") {
    AboutView()
}
