//
//  AndroidTestsSection.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import SwiftUI

/// An Android project's tests: its module and build variant, if there's more than one to choose from,
/// and the module's tests, singly or a class at a time, each opened like a flow.
struct AndroidTestsSection: View {
    let project: AndroidTestsViewModel.Project
    let documentViewModel: DocumentViewModel

    private var viewModel: AndroidTestsViewModel {
        return self.documentViewModel.androidTests
    }

    var body: some View {
        Section("Android Tests in \(self.project.name)") {
            if let modules = self.project.modules {
                if self.project.showsModules {
                    Picker("Module", selection: self.moduleBinding) {
                        ForEach(modules, id: \.path) { module in
                            Text(module.path)
                                .tag(Optional(module.path))
                        }
                    }
                }

                self.variants

                if let choices = self.project.choices, let module = self.project.module {
                    ForEach(choices) { choice in
                        self.row(choice: choice, module: module)
                    }
                } else {
                    Text("It has no UI tests.")
                        .foregroundStyle(.secondary)
                }

                Button {
                    Task {
                        await self.viewModel.listTests(project: self.project.url, refresh: true)
                    }
                } label: {
                    Label("Refresh Tests", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.link)
                .disabled(self.project.moduleVariants == .loading)
                .help("Read the project's modules, variants and tests again")
            } else {
                ProgressView()
                    .controlSize(.small)
            }
        }
    }

    /// The module's build variants, if there's more than one to choose from, or how finding them is going. A
    /// test can't be picked before they're known.
    @ViewBuilder
    private var variants: some View {
        switch self.project.moduleVariants {
        case .loading:
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.small)

                Text("Asking Gradle for the build variants…")
            }

        case .ready(let variants):
            if self.project.showsVariants {
                Picker("Variant", selection: self.variantBinding) {
                    ForEach(variants, id: \.self) { variant in
                        Text(variant)
                            .tag(Optional(variant))
                    }
                }
            }

        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle")
                .foregroundStyle(.secondary)
                .lineLimit(4)
                .help(message)

        case nil:
            EmptyView()
        }
    }

    private var moduleBinding: Binding<String?> {
        return Binding(
            get: {
                return self.project.modulePath
            },
            set: { module in
                if let module {
                    self.viewModel.choose(module: module, project: self.project.url)
                }
            }
        )
    }

    private var variantBinding: Binding<String?> {
        return Binding(
            get: {
                return self.project.variant
            },
            set: { variant in
                if let variant {
                    self.viewModel.choose(variant: variant, project: self.project.url)
                }
            }
        )
    }

    private func row(choice: AndroidTestChoice, module: AndroidTestModule) -> some View {
        TestRow(name: choice.title,
                isOpen: self.documentViewModel.isOpen(androidTest: choice.id, module: module.path, project: self.project.url)) {
            if let variant = self.project.variant {
                self.documentViewModel.open(androidTest: choice.id, module: module.path, variant: variant, project: self.project.url)
            }
        }
        .disabled(self.project.variant == nil)
        .help(choice.id)
    }
}
