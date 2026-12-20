//
//  OutputView.swift
//  TapCap
//
//  Created on 12/17/26.
//

import SwiftUI

/// The output drawer: everything the test printed, live during a take and otherwise for the selected take,
/// under any warnings, which stay put while the output scrolls.
struct OutputView: View {
    let viewModel: RecordingViewModel

    var body: some View {
        VStack(spacing: 0) {
            if !self.viewModel.warnings.isEmpty {
                self.warnings

                Divider()
            }

            self.output
        }
        // As wide as it's given, whatever it holds: the panes above it decide the width, not the output.
        .frame(minWidth: 0, idealWidth: 0, maxWidth: .infinity)
        .background(.background.secondary)
    }

    private var warnings: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(self.viewModel.warnings.enumerated()), id: \.offset) { item in
                Label {
                    Text(item.element)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
    }

    private var output: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    if self.viewModel.output.isEmpty {
                        Text("What the test prints shows here, live during a take, and for the take selected.")
                            .foregroundStyle(.secondary)
                    }

                    // Long lines wrap: laid out whole, one line would make the drawer as wide as itself, wider
                    // than the window has room for, and the window would lay itself out again and again until
                    // AppKit gave up and TapCap crashed.
                    ForEach(Array(self.viewModel.output.enumerated()), id: \.offset) { item in
                        Text(item.element)
                            .font(.system(.callout, design: .monospaced))
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                            .id(item.offset)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
            }
            .onChange(of: self.viewModel.output.count) { oldCount, count in
                proxy.scrollTo(count - 1, anchor: .bottom)
            }
        }
    }
}
