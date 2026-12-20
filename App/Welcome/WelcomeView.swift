//
//  WelcomeView.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import SwiftUI

/// The welcome sheet: what TapCap does in a line, then what this Mac has of what it works with, each with a
/// way to get it.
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

            switch self.viewModel.viewState {
            case .checking:
                ProgressView("Checking this Mac…")
                    .frame(maxWidth: .infinity, minHeight: 200)

            case .checked(let checks):
                WelcomeChecksView(viewModel: self.viewModel, checks: checks)
            }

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

/// What the check found: for each tool, why someone would want it and whether it's here. None is required.
struct WelcomeChecksView: View {
    let viewModel: WelcomeViewModel
    let checks: WelcomeViewModel.Checks

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            WelcomeRow(state: self.checks.xcode == nil ? .optional : .ready, title: "Xcode",
                       purpose: "For iOS simulators: record Maestro flows, UI tests, or touches you make yourself.",
                       status: self.checks.xcode.map { version in
                           return "Version \(version)."
                       } ?? "Not found.")

            // What TapCap uses is the Android SDK (the emulator and adb), which Android Studio downloads the
            // first time it's set up; it's named for Android Studio because that's what people install.
            WelcomeRow(state: self.checks.hasAndroidSDK ? .ready : .optional, title: "Android Studio",
                       purpose: "For Android emulators: record Maestro flows, instrumented tests, or touches you make yourself.",
                       status: self.checks.hasAndroidSDK ? "Android SDK found." : "Android SDK not found. Android Studio downloads it when you first set it up.")

            WelcomeRow(state: self.checks.hasMaestro ? .ready : .optional, title: "Maestro",
                       purpose: "Runs Maestro flows on simulators and emulators.",
                       status: self.checks.hasMaestro ? self.checks.maestroVersion.map { version in
                           return "Version \(version)."
                       } ?? "Installed." : "Not installed.") {
                if !self.checks.hasMaestro {
                    Link("Get Maestro…", destination: Maestro.installPage)
                }
            }

            self.commandLineToolRow
        }
    }

    @ViewBuilder
    private var commandLineToolRow: some View {
        let title = "tapcap command"
        let purpose = "Records and renders from Terminal or scripts, with the same features as the app."

        switch self.checks.commandLineTool {
        case .installed:
            WelcomeRow(state: .ready, title: title, purpose: purpose, status: "Installed. Type tapcap --help in Terminal.")

        case .notInstalled:
            WelcomeRow(state: .optional, title: title, purpose: purpose, status: "Not installed.") {
                self.installButton(title: "Install…")
            }

        case .elsewhere(let path):
            WelcomeRow(state: .optional, title: title, purpose: purpose, status: "Runs another copy of TapCap (\(path)).") {
                self.installButton(title: "Use This Copy…")
            }

        case .notInApplications:
            WelcomeRow(state: .optional, title: title, purpose: purpose, status: "To install it, move TapCap to your Applications folder first.")

        case .blocked:
            WelcomeRow(state: .optional, title: title, purpose: purpose,
                       status: "Something else is already at /usr/local/bin/tapcap. Remove it to install TapCap's.")
        }
    }

    private func installButton(title: String) -> some View {
        Button(title) {
            Task {
                await self.viewModel.installCommandLineTool()
            }
        }
        .disabled(self.viewModel.isInstalling)
    }
}

/// How a tool on the welcome sheet stands.
private enum WelcomeRowState {
    case ready

    /// Not found: needed only for some things.
    case optional
}

/// One line of the welcome sheet: a mark for how it stands, what it is, and what to do about it.
private struct WelcomeRow<Action: View>: View {
    let state: WelcomeRowState
    let title: String

    /// Why someone would want it.
    let purpose: String

    /// Whether it was found.
    let status: String
    @ViewBuilder let action: Action

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            self.mark
                .frame(width: 20)

            VStack(alignment: .leading, spacing: 2) {
                Text(self.title)
                    .font(.headline)

                Text(self.purpose)
                    .fixedSize(horizontal: false, vertical: true)

                Text(self.status)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 12)

            self.action
        }
    }

    @ViewBuilder
    private var mark: some View {
        switch self.state {
        case .ready:
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)

        case .optional:
            Image(systemName: "circle.dashed")
                .foregroundStyle(.secondary)
        }
    }

    init(state: WelcomeRowState, title: String, purpose: String, status: String, @ViewBuilder action: () -> Action) {
        self.state = state
        self.title = title
        self.purpose = purpose
        self.status = status
        self.action = action()
    }
}

extension WelcomeRow where Action == EmptyView {
    init(state: WelcomeRowState, title: String, purpose: String, status: String) {
        self.init(state: state, title: title, purpose: purpose, status: status) {
            EmptyView()
        }
    }
}

#Preview("Nothing found") {
    WelcomeChecksView(viewModel: WelcomeViewModel(),
                      checks: .init(xcode: nil, hasMaestro: false, maestroVersion: nil, hasAndroidSDK: false, commandLineTool: .notInstalled))
        .padding(28)
        .frame(width: 600)
}

#Preview("Xcode only") {
    WelcomeChecksView(viewModel: WelcomeViewModel(),
                      checks: .init(xcode: "27.2", hasMaestro: false, maestroVersion: nil, hasAndroidSDK: false, commandLineTool: .installed))
        .padding(28)
        .frame(width: 600)
}
