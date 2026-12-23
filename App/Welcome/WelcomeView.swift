//
//  WelcomeView.swift
//  TapCap
//
//  Created on 12/20/26.
//

import SwiftUI

/// The welcome sheet: what TapCap does in a line, the `tapcap` command, with a way to install it, and what AI agents
/// need to use TapCap.
struct WelcomeView: View {
    let viewModel: WelcomeViewModel
    @Bindable private var aiApps: AIAppsViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 36) {
            VStack(spacing: 16) {
                Image(.logoHorizontal)
                    .resizable()
                    .scaledToFit()
                    .frame(height: 96)
                    .accessibilityLabel(.menuWelcome)

                Text(.welcomeSubtitle)
                    .font(.title2)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)

            VStack(alignment: .leading, spacing: 24) {
                CommandLineToolRow(viewModel: self.viewModel)

                ForEach(AIAppPart.allCases, id: \.self) { part in
                    HStack(alignment: .firstTextBaseline, spacing: 14) {
                        Image(systemName: part == .server ? "sparkles" : "book")
                            .foregroundStyle(.secondary)
                            .frame(width: 20)

                        AIAppsRow(viewModel: self.aiApps, part: part)
                    }
                    .font(.title3)
                }
            }

            HStack {
                Text(.welcomeOpenAgain)
                    .foregroundStyle(.secondary)

                Spacer()

                Button(.welcomeGetStarted) {
                    self.viewModel.getStarted()
                }
                .keyboardShortcut(.defaultAction)
                .mainButton()
                .controlSize(.large)
            }
        }
        .padding(40)
        .frame(width: 700)
        .errorAlert(message: self.$aiApps.errorMessage)
        .task {
            await self.aiApps.refresh()
        }
    }

    init(viewModel: WelcomeViewModel) {
        self.viewModel = viewModel
        self.aiApps = viewModel.aiApps
    }
}

/// The `tapcap` command: what it's for, whether it's installed, and the button that installs it.
private struct CommandLineToolRow: View {
    let viewModel: WelcomeViewModel

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Image(systemName: self.viewModel.commandLineTool == .installed ? "checkmark.circle.fill" : "terminal")
                .foregroundStyle(self.viewModel.commandLineTool == .installed ? .green : .secondary)
                .frame(width: 20)

            VStack(alignment: .leading, spacing: 4) {
                Text(.appCliName)
                    .fontWeight(.semibold)

                Text(.welcomeCliDescription)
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
                .controlSize(.large)
                .disabled(self.viewModel.isInstalling)
            }
        }
        .font(.title3)
    }

    private var status: LocalizedStringResource {
        switch self.viewModel.commandLineTool {
        case .installed:
            return .welcomeCliInstalled

        case .notInstalled:
            return .welcomeCliNotInstalled

        case .elsewhere(let path):
            return .welcomeCliElsewhere(path: path)

        case .cantInstallHere:
            return .welcomeCliCantInstallHere

        case .blocked:
            return .welcomeCliBlocked
        }
    }

    /// The install button's title, or nil when there's nothing to install.
    private var buttonTitle: LocalizedStringResource? {
        switch self.viewModel.commandLineTool {
        case .notInstalled:
            return .welcomeCliInstall

        case .elsewhere:
            return .welcomeCliUseThisCopy

        case .installed, .cantInstallHere, .blocked:
            return nil
        }
    }
}

#Preview("Welcome") {
    WelcomeView(viewModel: WelcomeViewModel())
}
