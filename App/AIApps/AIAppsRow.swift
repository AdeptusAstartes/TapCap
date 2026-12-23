//
//  AIAppsRow.swift
//  TapCap
//
//  Created on 12/22/26.
//

import SwiftUI

/// In the welcome sheet: TapCap's MCP server or its skill, with a button for each AI agent on this Mac. A checkmark takes
/// a button's place once it's been clicked; Settings is where TapCap is removed.
struct AIAppsRow: View {
    let viewModel: AIAppsViewModel
    let part: AIAppPart

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            AIAppsDescription(viewModel: self.viewModel, part: self.part)

            if self.viewModel.canAdd && !self.viewModel.apps(part: self.part).isEmpty {
                HStack(spacing: 12) {
                    ForEach(self.viewModel.apps(part: self.part), id: \.self) { app in
                        self.button(choice: AIAppsViewModel.Choice(part: self.part, app: app))
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func button(choice: AIAppsViewModel.Choice) -> some View {
        if self.viewModel.added.contains(choice) {
            Label {
                Text(choice.app.title)
            } icon: {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .accessibilityLabel(.aiAppsAdded)
            }
        } else {
            AddButton(viewModel: self.viewModel, choice: choice, title: .aiAppsAddTo(app: String(localized: choice.app.title)))
        }
    }
}

/// In Settings: the same, with a line for each app, where it can also be removed.
struct AIAppsSection: View {
    let viewModel: AIAppsViewModel
    let part: AIAppPart

    var body: some View {
        Section {
            AIAppsDescription(viewModel: self.viewModel, part: self.part)

            if self.viewModel.canAdd {
                ForEach(self.viewModel.apps(part: self.part), id: \.self) { app in
                    LabeledContent {
                        self.buttons(choice: AIAppsViewModel.Choice(part: self.part, app: app))
                    } label: {
                        Text(app.title)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func buttons(choice: AIAppsViewModel.Choice) -> some View {
        if self.viewModel.added.contains(choice) {
            HStack(spacing: 12) {
                Label {
                    Text(.aiAppsAdded)
                } icon: {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                }

                if choice.app == .claudeDesktop {
                    // Only Claude can remove an extension.
                    Text(.aiAppsRemoveInClaude)
                        .foregroundStyle(.secondary)
                } else {
                    Button(.aiAppsRemove) {
                        Task {
                            await self.viewModel.remove(choice: choice)
                        }
                    }
                    .disabled(self.viewModel.isChanging)
                }
            }
        } else {
            AddButton(viewModel: self.viewModel, choice: choice, title: .aiAppsAdd)
        }
    }
}

/// Adds TapCap to an app. Its tooltip says which file that changes.
private struct AddButton: View {
    let viewModel: AIAppsViewModel
    let choice: AIAppsViewModel.Choice
    let title: LocalizedStringResource

    var body: some View {
        Button(self.title) {
            Task {
                await self.viewModel.add(choice: self.choice)
            }
        }
        .disabled(self.viewModel.isChanging)
        .help(self.choice.change(location: self.viewModel.location(choice: self.choice)))
    }
}

/// What the MCP server or the skill is for, and what to do once it's been added.
private struct AIAppsDescription: View {
    let viewModel: AIAppsViewModel
    let part: AIAppPart

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(self.part.title)
                    .fontWeight(.semibold)

                // Both do the same job, and nobody needs both.
                if self.part == .server {
                    Text(.aiAppsServerRecommended)
                        .foregroundStyle(.secondary)
                }
            }

            Text(self.part.explanation)

            if let note = self.note {
                Text(note)
                    .foregroundStyle(.secondary)
            }

            // Not grey like the notes: until it's done, TapCap seems to be missing from the app.
            if let nextStep = self.nextStep {
                Label {
                    Text(nextStep)
                        .fontWeight(.medium)
                } icon: {
                    Image(systemName: "arrow.clockwise.circle.fill")
                        .foregroundStyle(.orange)
                }
                .padding(.top, 4)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var note: LocalizedStringResource? {
        if !self.viewModel.canAdd {
            return .aiAppsCantAddHere
        }

        if self.viewModel.apps(part: self.part).isEmpty {
            return self.part == .server ? .aiAppsServerNoApps : .aiAppsSkillNoApps
        }

        return nil
    }

    /// What to do about what was just added.
    private var nextStep: LocalizedStringResource? {
        guard let added = self.viewModel.lastAdded, added.part == self.part else {
            return nil
        }

        // Its own window is waiting for an answer.
        if added.app == .claudeDesktop && !self.viewModel.added.contains(added) {
            return .aiAppsInstallInClaude
        }

        return added.nextStep
    }
}

// MARK: - Text
extension AIApp {
    var title: LocalizedStringResource {
        switch self {
        case .claudeDesktop:
            return .aiAppsClaudeDesktop

        case .chatGPT:
            return .aiAppsChatGPT

        case .claudeCode:
            return .aiAppsClaudeCode
        }
    }
}

extension AIAppPart {
    var title: LocalizedStringResource {
        switch self {
        case .server:
            return .aiAppsServer

        case .skill:
            return .aiAppsSkill
        }
    }

    var explanation: LocalizedStringResource {
        switch self {
        case .server:
            return .aiAppsServerDescription

        case .skill:
            return .aiAppsSkillDescription
        }
    }
}

private extension AIAppsViewModel.Choice {
    /// What to do to start using it.
    var nextStep: LocalizedStringResource {
        // The desktop apps read their servers when they open, and not when a session starts.
        switch (self.part, self.app) {
        case (.server, .chatGPT):
            return .aiAppsRestartChatGPT

        case (.server, .claudeDesktop):
            return .aiAppsRestartClaude

        default:
            return .aiAppsNewSession(app: String(localized: self.app.title))
        }
    }

    func change(location: String?) -> LocalizedStringResource {
        guard let location else {
            return .aiAppsExtensionChange
        }

        switch self.part {
        case .server:
            return .aiAppsServerChange(path: location)

        case .skill:
            return .aiAppsSkillChange(path: location)
        }
    }
}
