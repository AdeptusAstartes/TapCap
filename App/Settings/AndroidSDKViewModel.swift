//
//  AndroidSDKViewModel.swift
//  TapCap
//
//  Created on 12/29/26.
//

import TapCapCore
import Foundation

/// Which Android SDK TapCap uses, for adb, the emulator, and Gradle: the one it finds, or one the person chose. For
/// the whole Mac, not a project, and `tapcap` and AI agents use the same one.
@MainActor
@Observable
final class AndroidSDKViewModel {

    /// The folder chosen, or nil to find it.
    private(set) var chosenPath: String?

    /// Where the SDK in use is, or what's wrong.
    private(set) var details = ""

    /// An error to show in an alert.
    var errorMessage: String?

    /// Called when another is chosen: it may see other emulators.
    @ObservationIgnored var changed: (() -> Void)?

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

    init() {
        self.chosenPath = TapCapState.load().androidSDKPath
    }

    /// Finds the SDK in use.
    func load() {
        do {
            self.details = try AndroidSDK.folder(chosen: self.chosenPath) ?? String(localized: .settingsAndroidSDKNotFound)
        } catch {
            self.details = String(describing: error)
        }
    }

    private func choose() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let found = try? AndroidSDK.folder(chosen: self.chosenPath)
        let start = found.map { path in
            return URL(fileURLWithPath: path)
        } ?? home.appendingPathComponent("Library/Android/sdk")

        if let url = self.finderManager.chooseFolder(startingAt: start, message: .settingsAndroidSDKChooseMessage, showsHiddenFiles: true) {
            self.check(path: url.path)
        }
    }

    /// Uses a folder if it's an Android SDK. Otherwise says it isn't, and keeps the one in use.
    func check(path: String) {
        guard AndroidSDK.isSDK(folder: path) else {
            self.errorMessage = String(describing: AndroidSDKError.notAnSDK(path))
            return
        }

        self.use(path: path)
    }

    private func use(path: String?) {
        self.chosenPath = path
        TapCapState.remember(androidSDKPath: path)
        self.load()
        self.changed?()
    }
}
