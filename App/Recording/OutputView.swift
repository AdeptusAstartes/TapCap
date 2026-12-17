//
//  OutputView.swift
//  Adept
//
//  Created on 12/17/26.
//

import SwiftUI

/// The output drawer: everything the test printed during the current or last take, under any warnings,
/// which stay put while the output scrolls.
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
            .onChange(of: self.viewModel.output.count) { oldCount, count in
                proxy.scrollTo(count - 1, anchor: .bottom)
            }
        }
    }
}
