//
//  TakesView.swift
//  Adept
//
//  Created on 12/15/26.
//

import AdeptCore
import SwiftUI

/// The workspace's flows (when a workspace is open) and the open flow's takes, newest first.
struct TakesSidebar: View {
    @Bindable var viewModel: TakesViewModel
    let documentViewModel: DocumentViewModel

    var body: some View {
        List(selection: self.$viewModel.selection) {
            if let workspace = self.documentViewModel.workspace {
                Section("Flows in \(workspace.name)") {
                    ForEach(workspace.flows, id: \.self) { flow in
                        FlowRow(name: self.relativeName(flow: flow, workspace: workspace),
                                isOpen: flow == self.documentViewModel.flowURL) {
                            self.documentViewModel.open(flow: flow)
                        }
                    }
                }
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

/// A flow in the workspace. Clicking it opens it.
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

        Button(role: .destructive) {
            Task {
                await self.viewModel.delete(take: self.take)
            }
        } label: {
            Label("Move to Trash", systemImage: "trash")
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

/// The bar under the panes. Clicking it opens or closes the Maestro output drawer. During a take
/// or render it shows what's happening, the touch count and Maestro's newest line; after a failed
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
                    Label("The flow failed. Show Maestro's output to see why.", systemImage: "xmark.octagon.fill")
                        .foregroundStyle(.red)
                } else {
                    Label("Maestro Output", systemImage: "terminal")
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
        .help(self.layoutViewModel.isOutputShown ? "Hide Maestro's output" : "Show Maestro's output")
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

/// The Maestro output drawer: everything Maestro printed during the current or last take.
struct MaestroOutputView: View {
    let viewModel: TakesViewModel

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    if self.viewModel.maestroOutput.isEmpty {
                        Text("Maestro's output shows here during a take.")
                            .foregroundStyle(.secondary)
                    }

                    ForEach(Array(self.viewModel.maestroOutput.enumerated()), id: \.offset) { item in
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
            .onChange(of: self.viewModel.maestroOutput.count) { oldCount, count in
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
