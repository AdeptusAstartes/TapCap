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
        List(selection: self.$viewModel.selectedTakeID) {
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
                    if self.viewModel.takes.isEmpty {
                        Text("No takes yet. Click Record Take.")
                            .foregroundStyle(.secondary)
                    }

                    ForEach(self.viewModel.takes) { take in
                        TakeRow(take: take)
                            .tag(take.id)
                            .contextMenu {
                                TakeMenu(take: take, viewModel: self.viewModel)
                            }
                    }
                }
            }
        }
        .listStyle(.sidebar)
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

        Button {
            self.viewModel.openPreview(take: self.take)
        } label: {
            Label("Open preview.mp4", systemImage: "film")
        }
        .disabled(!self.take.exported)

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

/// A take or export in progress: the phase, Maestro's output, and rendering progress.
struct TakeRunView: View {
    let viewModel: TakesViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                ProgressView()
                    .controlSize(.small)

                Text(self.viewModel.phaseText)
                    .font(.headline)

                Spacer()

                if case .taking = self.viewModel.viewState {
                    Text("\(self.viewModel.liveTouches) touches so far")
                        .foregroundStyle(.secondary)
                }
            }

            if self.showsProgress {
                ProgressView(value: self.viewModel.progress)
            }

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(self.viewModel.maestroOutput.enumerated()), id: \.offset) { item in
                            Text(item.element)
                                .font(.system(.callout, design: .monospaced))
                                .textSelection(.enabled)
                                .id(item.offset)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                }
                .background(.background.secondary)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .onChange(of: self.viewModel.maestroOutput.count) { _, count in
                    proxy.scrollTo(count - 1, anchor: .bottom)
                }
            }
        }
        .padding(16)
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
