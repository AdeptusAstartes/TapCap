//
//  OutputView.swift
//  Adept
//
//  Created on 12/17/26.
//

import SwiftUI

/// The output drawer: everything the test printed during the current or last take.
struct OutputView: View {
    let viewModel: RecordingViewModel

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
