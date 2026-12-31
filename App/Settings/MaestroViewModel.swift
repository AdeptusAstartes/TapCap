//
//  MaestroViewModel.swift
//  TapCap
//
//  Created on 12/29/26.
//

import TapCapCore
import Foundation

/// Which Maestro runs flows: the one TapCap finds, or one the person chose. For the whole Mac, not a project, and
/// `tapcap` and AI agents run the same one.
@MainActor
@Observable
final class MaestroViewModel {

    /// The program chosen, or nil to find it.
    private(set) var chosenPath: String?

    /// Where the Maestro in use is, its version, and what's wrong with it, if anything is.
    private(set) var path: String?
    private(set) var version: String?
    private(set) var problem: String?

    /// Whether a program that was just picked is being checked.
    private(set) var isChecking = false

    /// An error to show in an alert.
    var errorMessage: String?

    private let finderManager = FinderManager()

    var choice: ToolChoice {
        get {
            return self.chosenPath == nil ? .automatic : .custom
        }
        set {
            switch newValue {
            case .automatic:
                self.use(path: nil)

            case .custom:
                break

            case .choose:
                self.choose()
            }
        }
    }

    /// "/opt/homebrew/bin/maestro · 2.14.0", or what's wrong.
    var details: String {
        if let problem = self.problem {
            return problem
        }

        return [self.path, self.version].compactMap { part in
            return part
        }.joined(separator: " · ")
    }

    init() {
        self.chosenPath = TapCapState.load().maestroPath
    }

    /// Finds the Maestro in use, and asks it for its version, which takes it a second.
    func load() async {
        self.version = nil
        self.problem = nil

        do {
            let path = try Maestro.executable(chosen: self.chosenPath)
            self.path = path
            let version = try await Maestro.version(executable: path)

            // Another may have been chosen meanwhile.
            if self.path == path {
                self.version = version
            }
        } catch {
            self.problem = String(describing: error)
        }
    }

    private func choose() {
        let start = URL(fileURLWithPath: self.path ?? "/opt/homebrew/bin/maestro")

        guard let url = self.finderManager.chooseProgram(startingAt: start, message: .settingsMaestroChooseMessage) else {
            return
        }

        Task {
            await self.check(path: url.path)
        }
    }

    /// Uses a program if it answers as Maestro does. Otherwise says why not, and keeps the one in use.
    func check(path: String) async {
        self.isChecking = true

        defer {
            self.isChecking = false
        }

        do {
            _ = try await Maestro.version(executable: try Maestro.executable(chosen: path))
            self.use(path: path)
        } catch let error as MaestroError {
            self.errorMessage = String(describing: error)
        } catch {
            // It ran, and failed, or couldn't be started.
            self.errorMessage = "\(MaestroError.notMaestro(path))\n\n\(error)"
        }
    }

    private func use(path: String?) {
        self.chosenPath = path
        TapCapState.remember(maestroPath: path)

        Task {
            await self.load()
        }
    }
}
