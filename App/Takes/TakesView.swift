//
//  TakesView.swift
//  Adept
//
//  Created on 12/15/26.
//

import AdeptCore
import SwiftUI

/// The open folder's flows and UI tests, and the open flow's or test's takes, newest first.
struct TakesSidebar: View {
    @Bindable var viewModel: TakesViewModel
    let documentViewModel: DocumentViewModel

    var body: some View {
        List(selection: self.$viewModel.selection) {
            if let workspace = self.documentViewModel.workspace, !workspace.flows.isEmpty {
                Section("Flows in \(workspace.name)") {
                    ForEach(workspace.flows, id: \.self) { flow in
                        FlowRow(name: self.relativeName(flow: flow, workspace: workspace),
                                isOpen: flow == self.documentViewModel.flowURL) {
                            self.documentViewModel.open(flow: flow)
                        }
                    }
                }
            }

            ForEach(self.documentViewModel.uiTests.projects) { project in
                UITestsSection(project: project, documentViewModel: self.documentViewModel,
                               selectedDeviceID: self.viewModel.selectedDeviceID, deviceName: self.viewModel.selectedDevice?.name)
            }

            if self.documentViewModel.file != nil {
                Section("Takes") {
                    if self.viewModel.takes.isEmpty && self.viewModel.unreadableTakes.isEmpty {
                        Text("No takes yet. Click Record Take.")
                            .foregroundStyle(.secondary)
                    }

                    // Each take expands to its videos; clicking the take plays the combined one.
                    ForEach(self.viewModel.takes) { take in
                        DisclosureGroup(isExpanded: self.expansion(take: take)) {
                            ForEach(TakeVideo.allCases, id: \.self) { video in
                                TakeVideoRow(video: video, exists: self.viewModel.exists(take: take, video: video))
                                    .tag(TakesViewModel.selectionID(take: take, video: video))
                                    .contextMenu {
                                        TakeVideoMenu(take: take, video: video, viewModel: self.viewModel)
                                    }
                            }
                        } label: {
                            TakeRow(take: take)
                                .tag(take.id)
                                .contextMenu {
                                    TakeMenu(take: take, viewModel: self.viewModel)
                                }
                        }
                    }

                    ForEach(self.viewModel.unreadableTakes) { take in
                        UnreadableTakeRow(take: take)
                            .contextMenu {
                                Button {
                                    self.viewModel.showInFinder(unreadable: take)
                                } label: {
                                    Label("Show in Finder", systemImage: "folder")
                                }

                                Divider()

                                Button(role: .destructive) {
                                    Task {
                                        await self.viewModel.delete(unreadable: take)
                                    }
                                } label: {
                                    Label("Move to Trash", systemImage: "trash")
                                }
                                .disabled(self.viewModel.isBusy)
                            }
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .onDeleteCommand {
            Task {
                await self.viewModel.deleteSelectedTakes()
            }
        }
    }

    private func expansion(take: CLITake) -> Binding<Bool> {
        return Binding(
            get: {
                return self.viewModel.expandedTakes.contains(take.id)
            },
            set: { expanded in
                self.viewModel.setExpanded(take: take, expanded: expanded)
            }
        )
    }

    private func relativeName(flow: URL, workspace: MaestroWorkspace) -> String {
        return String(flow.path.dropFirst(workspace.folder.path.count + 1))
    }
}

/// A project's UI tests: its scheme, a button to list the scheme's tests (which builds them for
/// the chosen simulator), and the tests, each opened like a flow.
private struct UITestsSection: View {
    let project: UITestsViewModel.Project
    let documentViewModel: DocumentViewModel
    let selectedDeviceID: String?

    /// The simulator the tests are built for, by name.
    let deviceName: String?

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
                        FlowRow(name: Self.shortName(test: test),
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

                Text("Building tests for \(self.deviceName ?? "the simulator")…")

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
        .help(self.selectedDeviceID == nil ? "Boot a simulator: listing tests builds them for it" : "Build the scheme's tests for the simulator and list them")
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

/// A flow in the workspace, or a UI test. Clicking it opens it.
private struct FlowRow: View {
    let name: String
    let isOpen: Bool
    let open: () -> Void

    var body: some View {
        Button {
            self.open()
        } label: {
            Label(self.name, systemImage: self.isOpen ? "play.rectangle.fill" : "play.rectangle")
                .fontWeight(self.isOpen ? .semibold : .regular)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// What can be done with a take, on right-click.
private struct TakeMenu: View {
    let take: CLITake
    let viewModel: TakesViewModel

    var body: some View {
        Button {
            self.viewModel.play(take: self.take)
        } label: {
            Label("Play", systemImage: "play")
        }

        Button {
            self.viewModel.export(take: self.take)
        } label: {
            Label(self.take.exported ? "Re-render" : "Render", systemImage: "arrow.clockwise")
        }
        .disabled(self.viewModel.isBusy)

        Divider()

        Button {
            self.viewModel.showInFinder(take: self.take)
        } label: {
            Label("Show in Finder", systemImage: "folder")
        }

        Button {
            self.viewModel.copyPath(take: self.take)
        } label: {
            Label("Copy Path", systemImage: "doc.on.doc")
        }

        Divider()

        let takes = self.viewModel.takesToDelete(from: self.take)

        Button(role: .destructive) {
            Task {
                await self.viewModel.delete(takes: takes)
            }
        } label: {
            Label(takes.count > 1 ? "Move \(takes.count) Takes to Trash" : "Move to Trash", systemImage: "trash")
        }
        .disabled(self.viewModel.isBusy)
    }
}

/// One of a take's videos, under the take.
private struct TakeVideoRow: View {
    let video: TakeVideo
    let exists: Bool

    var body: some View {
        HStack {
            Label(self.video.title, systemImage: self.symbol)

            if !self.exists {
                Text(self.video == .recording ? "missing" : "not rendered")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .foregroundStyle(self.exists ? .primary : .secondary)
    }

    private var symbol: String {
        switch self.video {
        case .recording:
            return "video"

        case .touchOverlay:
            return "hand.tap"

        case .combined:
            return "film.stack"
        }
    }
}

/// What can be done with one of a take's videos, on right-click.
private struct TakeVideoMenu: View {
    let take: CLITake
    let video: TakeVideo
    let viewModel: TakesViewModel

    var body: some View {
        let exists = self.viewModel.exists(take: self.take, video: self.video)

        Button {
            self.viewModel.play(take: self.take, video: self.video)
        } label: {
            Label("Play", systemImage: "play")
        }
        .disabled(!exists)

        Button {
            self.viewModel.open(take: self.take, video: self.video)
        } label: {
            Label("Open in Default App", systemImage: "arrow.up.forward.app")
        }
        .disabled(!exists)

        Divider()

        Button {
            self.viewModel.showInFinder(take: self.take, video: self.video)
        } label: {
            Label("Show in Finder", systemImage: "folder")
        }
        .disabled(!exists)

        Button {
            self.viewModel.copyPath(take: self.take, video: self.video)
        } label: {
            Label("Copy Path", systemImage: "doc.on.doc")
        }
    }
}

/// A take that can't be read: its folder name and why, so it's never silently missing.
private struct UnreadableTakeRow: View {
    let take: CLIUnreadableTake

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(self.take.name, systemImage: "exclamationmark.triangle")
                .foregroundStyle(.secondary)

            Text("Can't read this take. \(self.take.reason)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(3)
        }
        .padding(.vertical, 2)
    }
}

private struct TakeRow: View {
    let take: CLITake

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(self.take.recordingStart.formatted(date: .abbreviated, time: .standard))

            HStack(spacing: 6) {
                Image(systemName: self.resultSymbol)
                    .foregroundStyle(self.resultColor)

                Text("\(self.take.touches) touches · \(self.take.device)")

                if !self.take.exported {
                    Text("· not rendered")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }

    private var resultSymbol: String {
        switch self.take.passed {
        case .some(true):
            return "checkmark.circle.fill"

        case .some(false):
            return "xmark.circle.fill"

        case .none:
            return "stop.circle.fill"
        }
    }

    private var resultColor: Color {
        switch self.take.passed {
        case .some(true):
            return .green

        case .some(false):
            return .red

        case .none:
            return .orange
        }
    }
}

/// The bar under the panes. Clicking it opens or closes the output drawer. During a take
/// or render it shows what's happening, the touch count and the output's newest line; after a failed
/// flow, that it failed.
struct TakeStatusLine: View {
    let viewModel: TakesViewModel
    let layoutViewModel: CenterLayoutViewModel

    var body: some View {
        Button {
            self.layoutViewModel.toggleOutput()
        } label: {
            HStack(spacing: 10) {
                if self.viewModel.isBusy {
                    ProgressView()
                        .controlSize(.small)

                    Text(self.viewModel.phaseText)
                        .fontWeight(.medium)

                    if case .taking = self.viewModel.viewState {
                        Text("\(self.viewModel.liveTouches) touches")
                            .foregroundStyle(.secondary)
                    }

                    if self.showsProgress {
                        ProgressView(value: self.viewModel.progress)
                            .frame(width: 120)
                    }
                } else if self.viewModel.lastTakeFailed {
                    Label("It failed. Show the output to see why.", systemImage: "xmark.octagon.fill")
                        .foregroundStyle(.red)
                } else {
                    Label("Output", systemImage: "terminal")
                        .foregroundStyle(.secondary)
                }

                if self.viewModel.isBusy, let line = self.viewModel.latestOutputLine {
                    Text(line)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }

                Spacer(minLength: 8)

                Image(systemName: self.layoutViewModel.isOutputShown ? "chevron.down" : "chevron.up")
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(.bar)
        .help(self.layoutViewModel.isOutputShown ? "Hide the output" : "Show the output")
    }

    private var showsProgress: Bool {
        switch self.viewModel.viewState {
        case .taking(let phase):
            return phase == "rendering"

        case .exporting:
            return true

        case .idle:
            return false
        }
    }
}

/// The output drawer: everything the test printed during the current or last take.
struct OutputView: View {
    let viewModel: TakesViewModel

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    if self.viewModel.output.isEmpty {
                        Text("The test's output shows here during a take.")
                            .foregroundStyle(.secondary)
                    }

                    ForEach(Array(self.viewModel.output.enumerated()), id: \.offset) { item in
                        Text(item.element)
                            .font(.system(.callout, design: .monospaced))
                            .textSelection(.enabled)
                            .id(item.offset)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
            }
            .background(.background.secondary)
            .onChange(of: self.viewModel.output.count) { oldCount, count in
                proxy.scrollTo(count - 1, anchor: .bottom)
            }
        }
    }
}

/// The player's pane while the selected take renders.
struct RenderProgressView: View {
    let viewModel: TakesViewModel

    var body: some View {
        VStack(spacing: 12) {
            Text(self.viewModel.phaseText)
                .foregroundStyle(.secondary)

            ProgressView(value: self.viewModel.progress)
                .frame(maxWidth: 240)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
