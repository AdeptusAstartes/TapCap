//
//  AndroidTestsSection.swift
//  Adept
//
//  Created on 12/17/26.
//

import AdeptCore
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
            if case .failed(let message) = self.project.viewState {
                Label(message, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.secondary)
                    .lineLimit(4)
                    .help(message)
            }

            if self.project.modules.count > 1 {
                Picker("Module", selection: self.moduleBinding) {
                    ForEach(self.project.modules, id: \.path) { module in
                        Text(module.path)
                            .tag(Optional(module.path))
                    }
                }
            }

            if let module = self.project.module {
                if module.variants.count > 1 {
                    Picker("Variant", selection: self.variantBinding) {
                        ForEach(module.variants, id: \.self) { variant in
                            Text(variant)
                                .tag(Optional(variant))
                        }
                    }
                }

                ForEach(AndroidTestChoice.choices(tests: module.tests)) { choice in
                    self.row(choice: choice, module: module)
                }
            } else if self.project.viewState == .ready {
                Text("It has no instrumented tests.")
                    .foregroundStyle(.secondary)
            }

            if self.project.viewState == .loading {
                HStack(spacing: 6) {
                    ProgressView()
                        .controlSize(.small)

                    Text("Asking Gradle for the tests…")
                }
            } else {
                Button {
                    Task {
                        await self.viewModel.listTests(project: self.project.url)
                    }
                } label: {
                    Label("Refresh Tests", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.link)
                .help("Read the project's modules, variants and tests again")
            }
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
        .disabled(!choice.isRecordable || self.project.variant == nil)
        .help(choice.isRecordable ? choice.id : "This can't be recorded: it uses Compose's own test tools, which run too fast to watch. Tests that use UI Automator can be.")
    }
}
