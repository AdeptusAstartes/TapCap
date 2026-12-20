//
//  WelcomeView.swift
//  TapCap
//
//  Created on 12/20/26.
//

import SwiftUI

/// The welcome sheet: what TapCap does in a line, and the `tapcap` command, with a way to install it.
struct WelcomeView: View {
    let viewModel: WelcomeViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 16) {
                Image(nsImage: NSApplication.shared.applicationIconImage)
                    .resizable()
                    .frame(width: 64, height: 64)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Welcome to TapCap")
                        .font(.title.weight(.semibold))

                    Text("Record your app in a simulator or emulator, with every touch drawn on it.")
                        .foregroundStyle(.secondary)
                }
            }

            CommandLineToolRow(viewModel: self.viewModel)

            HStack {
                Text("Open this again from Help ▸ Welcome to TapCap.")
                    .font(.callout)
                    .foregroundStyle(.secondary)

                Spacer()

                Button("Get Started") {
                    self.viewModel.dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .controlSize(.large)
            }
        }
        .padding(28)
        .frame(width: 600)
    }
}

/// The `tapcap` command: what it's for, whether it's installed, and the button that installs it.
private struct CommandLineToolRow: View {
    let viewModel: WelcomeViewModel

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: self.viewModel.commandLineTool == .installed ? "checkmark.circle.fill" : "terminal")
                .foregroundStyle(self.viewModel.commandLineTool == .installed ? .green : .secondary)
                .frame(width: 20)

            VStack(alignment: .leading, spacing: 2) {
                Text("tapcap command")
                    .font(.headline)

                Text("Records and renders from Terminal or scripts, with the same features as the app.")
                    .fixedSize(horizontal: false, vertical: true)

                Text(self.status)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 12)

            if let title = self.buttonTitle {
                Button(title) {
                    Task {
                        await self.viewModel.installCommandLineTool()
                    }
                }
                .disabled(self.viewModel.isInstalling)
            }
        }
    }

    private var status: String {
        switch self.viewModel.commandLineTool {
        case .installed:
            return "Installed. Type tapcap --help in Terminal."

        case .notInstalled:
            return "Not installed."

        case .elsewhere(let path):
            return "Runs another copy of TapCap (\(path))."

        case .cantInstallHere:
            return "To install it, copy TapCap to your Applications folder first."

        case .blocked:
            return "Something else is already at /usr/local/bin/tapcap. Remove it to install TapCap's."
        }
    }

    /// The install button's title, or nil when there's nothing to install.
    private var buttonTitle: String? {
        switch self.viewModel.commandLineTool {
        case .notInstalled:
            return "Install…"

        case .elsewhere:
            return "Use This Copy…"

        case .installed, .cantInstallHere, .blocked:
            return nil
        }
    }
}

#Preview("Welcome") {
    WelcomeView(viewModel: WelcomeViewModel())
}
