//
//  CenterView.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import SwiftUI

/// The middle of the window: what to open with nothing open, otherwise what the toolbar's switcher shows and
/// the output drawer.
/// Recording is in the toolbar (`TakeControls`).
struct CenterView: View {
    let viewModel: AppViewModel

    private var documentViewModel: DocumentViewModel {
        return self.viewModel.document
    }

    private var layoutViewModel: CenterLayoutViewModel {
        return self.viewModel.centerLayout
    }

    var body: some View {
        switch self.documentViewModel.viewState {
        case .none:
            StartView(documentViewModel: self.documentViewModel)

        case .choosingFlow:
            self.message(title: self.documentViewModel.runner == .maestro ? "Pick a flow" : "Pick a test", text: self.choosingText, showsOpen: false)

        case .failed(let message):
            self.message(title: "Couldn't open that", text: message, showsOpen: true)

        case .open:
            self.openFlow
        }
    }

    private var choosingText: String {
        let text = "Choose what to record from the list on the left."

        if self.documentViewModel.runner == .xcuitest {
            return text + " UI tests appear there once they're built, which can take a few minutes the first time."
        }

        return text
    }

    private var openFlow: some View {
        VStack(spacing: 0) {
            CenterPaneView(viewModel: self.viewModel)
                // The app's main navigation, in the middle of the header, between what's showing and its controls.
                .overlay(alignment: .top) {
                    CenterModePicker(layoutViewModel: self.layoutViewModel, devicesViewModel: self.viewModel.devices)
                        .frame(height: 46)
                }
                .frame(minHeight: 240)

            self.statusLine

            // A panel under the center, as Xcode's debug area is, resized from its top edge. Not a split view: inside
            // the window's own split views (sidebar, center, style panel), one sent the layout into a loop that
            // crashed TapCap.
            if self.layoutViewModel.isOutputShown {
                OutputView(viewModel: self.viewModel.recording)
                    .frame(height: self.layoutViewModel.outputHeight)
                    .overlay(alignment: .top) {
                        ResizeHandle(layoutViewModel: self.layoutViewModel)
                    }
            }
        }
    }

    /// Always under the center: it opens the output drawer, and shows a take's progress.
    @ViewBuilder
    private var statusLine: some View {
        Divider()

        StatusLine(viewModel: self.viewModel.recording, layoutViewModel: self.layoutViewModel)
    }

    private func message(title: String, text: String, showsOpen: Bool) -> some View {
        VStack(spacing: 14) {
            Text(title)
                .font(.title2.weight(.semibold))

            Text(text)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 440)

            if showsOpen {
                HStack {
                    Button("New Project…") {
                        self.documentViewModel.chooseNewProject()
                    }

                    Button("Open Project…") {
                        self.documentViewModel.chooseExistingProject()
                    }
                }
                .controlSize(.large)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
