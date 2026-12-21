//
//  UITestsSection.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import SwiftUI

/// A project's UI tests: its scheme, a button to list the scheme's tests (which builds them for
/// the chosen simulator), and the tests, singly or a class or target at a time, each opened like a
/// flow.
struct UITestsSection: View {
    let project: UITestsViewModel.Project
    let documentViewModel: DocumentViewModel

    /// The simulator the tests are built for.
    let device: (any Device)?

    var body: some View {
        Section(.uiTestsTitle(name: self.project.name)) {
            switch self.project.viewState {
            case .loadingSchemes:
                ProgressView()
                    .controlSize(.small)

            case .failed(let message):
                Label(message, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.secondary)
                    .lineLimit(4)

                if !self.project.schemes.isEmpty {
                    self.listButton
                }

            case .ready, .listing:
                if self.project.showsSchemes {
                    Picker(.uiTestsScheme, selection: self.schemeBinding) {
                        ForEach(self.project.schemes, id: \.self) { scheme in
                            Text(scheme)
                                .tag(Optional(scheme))
                        }
                    }
                    .disabled(self.project.viewState == .listing)
                }

                if let choices = self.project.choices, let scheme = self.project.scheme {
                    if choices.isEmpty {
                        Text(.uiTestsNone(scheme: scheme))
                            .foregroundStyle(.secondary)
                    }

                    ForEach(choices) { choice in
                        TestRow(name: choice.title,
                                isOpen: self.documentViewModel.isOpen(test: choice.id, project: self.project.url)) {
                            self.documentViewModel.open(test: choice.id, project: self.project.url, scheme: scheme)
                        }
                        .help(choice.id)
                    }
                }

                if self.project.viewState == .listing {
                    self.building
                } else {
                    self.listButton
                }
            }
        }
    }

    /// While the tests build: for which simulator, how long so far, what it's doing, and (the
    /// first time) why it takes a while.
    private var building: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.small)

                Text(.uiTestsBuilding(device: self.device?.name ?? String(localized: .commonTheSimulator)))

                if let started = self.project.listingStarted {
                    TimelineView(.periodic(from: started, by: 1)) { context in
                        Text(Duration.seconds(context.date.timeIntervalSince(started)).formatted(.time(pattern: .minuteSecond)))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if let step = self.project.buildStep {
                Text(step)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            if self.project.tests == nil {
                Text(.uiTestsBuildingExplanation)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var listButton: some View {
        Button {
            Task {
                await self.documentViewModel.uiTests.listTests(project: self.project.url, refresh: true)
            }
        } label: {
            Label(self.project.tests == nil ? .uiTestsList : .testsRefresh, systemImage: "arrow.clockwise")
        }
        .buttonStyle(.link)
        .disabled(self.project.viewState == .listing || self.project.scheme == nil)
        .help(self.device == nil ? .uiTestsRefreshNoSimulator : .uiTestsRefreshHelp)
    }

    private var schemeBinding: Binding<String?> {
        return Binding(
            get: {
                return self.project.scheme
            },
            set: { scheme in
                if let scheme {
                    self.documentViewModel.uiTests.choose(scheme: scheme, project: self.project.url)
                }
            }
        )
    }
}
