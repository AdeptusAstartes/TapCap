//
//  UITestsSection.swift
//  Adept
//
//  Created on 12/17/26.
//

import AdeptCore
import SwiftUI

/// A project's UI tests: its scheme, a button to list the scheme's tests (which builds them for
/// the chosen simulator), and the tests, each opened like a flow.
struct UITestsSection: View {
    let project: UITestsViewModel.Project
    let documentViewModel: DocumentViewModel

    /// The simulator the tests are built for.
    let device: SimulatorDevice?

    var body: some View {
        Section("UI Tests in \(self.project.name)") {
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
                if self.project.schemes.count > 1 {
                    Picker("Scheme", selection: self.schemeBinding) {
                        ForEach(self.project.schemes, id: \.self) { scheme in
                            Text(scheme)
                                .tag(Optional(scheme))
                        }
                    }
                    .disabled(self.project.viewState == .listing)
                }

                if let tests = self.project.tests, let scheme = self.project.scheme {
                    if tests.isEmpty {
                        Text("\(scheme) has no tests.")
                            .foregroundStyle(.secondary)
                    }

                    ForEach(tests, id: \.self) { test in
                        TestRow(name: Self.shortName(test: test),
                                isOpen: self.documentViewModel.isOpen(test: test, project: self.project.url)) {
                            self.documentViewModel.open(test: test, project: self.project.url, scheme: scheme)
                        }
                        .help(test)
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

                Text("Building tests for \(self.device?.name ?? "the simulator")…")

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
                Text("The tests are built so they can be listed. The first time takes as long as a build in Xcode; after that it's quicker.")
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
            Label(self.project.tests == nil ? "List Tests" : "Refresh Tests", systemImage: "arrow.clockwise")
        }
        .buttonStyle(.link)
        .disabled(self.project.viewState == .listing || self.project.scheme == nil)
        .help(self.device == nil ? "Boot a simulator: listing tests builds them for it" : "Build the scheme's tests for the simulator and list them")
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

    /// "Class/testMethod": the target is the same for most of a project's UI tests.
    private static func shortName(test: String) -> String {
        return test.split(separator: "/").dropFirst().joined(separator: "/")
    }
}
