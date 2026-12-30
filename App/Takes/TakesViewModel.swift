//
//  TakesViewModel.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import Foundation

/// The open TapCap file's takes: the list, which are selected, and what can be done with them.
@MainActor
@Observable
final class TakesViewModel {
    private(set) var takes: [TakeSummary] = []

    /// Folders that look like takes but can't be read: shown, never hidden.
    private(set) var unreadableTakes: [UnreadableTake] = []

    /// What the sidebar has selected: takes (by their folders) and takes' videos (by their paths).
    /// With one selected, it plays (a take plays its combined video); with several, playback stays
    /// as it was, and they can be moved to the Trash together.
    var selection: Set<String> = [] {
        didSet {
            if self.selection != oldValue {
                self.selectionChanged()
            }
        }
    }

    /// Takes expanded in the sidebar to show their videos.
    private(set) var expandedTakes: Set<String> = []

    /// The take playing, by its ID, and which of its videos.
    private(set) var playingID: String?
    private(set) var playingVideo: TakeVideo = .combined

    /// The size it's playing at, or nil for the size it was recorded.
    private(set) var playingOutput: VideoOutput?

    /// An error to show in an alert.
    var errorMessage: String?

    /// Called when another take starts playing, or none (with its ID, or nil).
    @ObservationIgnored var playingChanged: ((String?) -> Void)?

    /// The presets people made, for the names of the styles copies were rendered in. Set by the app.
    @ObservationIgnored var customPresets: () -> [CustomPreset] = {
        return []
    }

    private let document: DocumentViewModel
    private let playback: PlaybackViewModel
    private let takePreview: TakePreviewViewModel
    private let recording: RecordingViewModel
    private let cliManager = CLIManager()
    private let finderManager = FinderManager()

    /// The window's, for Edit ▸ Undo of Move to Trash. Set by the app.
    @ObservationIgnored weak var undoManager: UndoManager?

    /// The takes that aren't copies of another, newest first.
    var originalTakes: [TakeSummary] {
        return self.takes.filter { take in
            return take.copyNumber == nil
        }
    }

    /// The take playing.
    var playing: TakeSummary? {
        return self.takes.first { take in
            return take.id == self.playingID
        }
    }

    /// When the take playing was recorded, as "Dec 16, 2026 at 10:35:26 AM", and whether it's a copy, or nil.
    var playingDate: String? {
        return self.playing?.title
    }

    /// Which of the take's videos the player is playing: "Combined", or for a take with other sizes, "Original · Combined".
    /// Nil if none is.
    var playingVideoTitle: String? {
        guard let playing = self.playing else {
            return nil
        }

        let video = String(localized: .core(name: self.playingVideo.title))

        if playing.outputs.isEmpty {
            return video
        }

        return "\(Self.sizeTitle(output: self.playingOutput)) · \(video)"
    }

    /// What a size is called: "App Store Preview", or "Original" for the size a take was recorded.
    static func sizeTitle(output: VideoOutput?) -> String {
        return String(localized: .core(name: output?.title ?? Take.originalFolderName))
    }

    /// What the preview shows of the take: "In the current style", or nil.
    var previewTitle: String? {
        return self.playing == nil ? nil : String(localized: .takeInCurrentStyle)
    }

    /// The style the playing take's videos were rendered in, or nil if it hasn't been rendered.
    var playingRenderedStyle: TouchStyle? {
        guard let take = self.playing, take.isExported else {
            return nil
        }

        return take.exportedSettings?.style
    }

    // Whether the playing take was rendered in the current style, or nil with nothing to compare: it was never
    // rendered, or its style wasn't saved.
    private var isRenderedInCurrentStyle: Bool? {
        guard let rendered = self.playingRenderedStyle, let current = self.document.file?.settings.style else {
            return nil
        }

        return rendered.drawsLike(other: current)
    }

    /// Whether the playing take's videos were rendered in a different style than the current one. Not with nothing
    /// to compare.
    var isPlayingOutOfDate: Bool {
        return self.isRenderedInCurrentStyle == false
    }

    /// Whether Click Track was turned on or off since the video playing was rendered. Only the original combined video
    /// has clicks, and only if the take's flow had a beat.
    var isClickTrackOutOfDate: Bool {
        guard let take = self.playing, take.hasBeat, take.isExported, self.playingVideo == .combined, self.playingOutput == nil,
              let rendered = take.exportedSettings else {
            return false
        }

        return rendered.clickTrack != self.document.hasClickTrack
    }

    /// Whether a preview in the current style would show something the take's rendered video doesn't. With nothing
    /// to compare, it would.
    var hasStyleChanges: Bool {
        return self.isRenderedInCurrentStyle != true
    }

    /// Plays or pauses the video the center shows, if it shows one (Take ▸ Play/Pause, the spacebar).
    func playOrPause(mode: CenterLayoutViewModel.Mode) {
        switch mode {
        case .device:
            break

        case .rendered:
            self.playback.playOrPause()

        case .preview:
            // With no style changes, there's a message in place of the preview.
            if self.hasStyleChanges {
                self.takePreview.playOrPause()
            }
        }
    }

    var canRender: Bool {
        return self.playingID != nil && !self.recording.isBusy
    }

    /// Whether the style can go back to the playing take's: not while another take is being made, which locks it.
    var canUsePlayingStyle: Bool {
        return !self.recording.isTaking
    }

    /// Whether a take can be picked in the sidebar: not during a take or a preview, since playing one would replace the
    /// live view.
    var canPickTakes: Bool {
        return !self.recording.isTaking && !self.recording.isPreviewing
    }

    /// Whether takes can be rendered or moved to the Trash: not while one is being made.
    var canChangeTakes: Bool {
        return !self.recording.isBusy
    }

    /// The takes selected in the sidebar (a selected video counts as its take), newest first.
    private var selectedTakes: [TakeSummary] {
        let ids = Set(self.selection.map { id in
            return self.takeID(of: id)
        })

        return self.takes.filter { take in
            return ids.contains(take.id)
        }
    }

    init(document: DocumentViewModel, playback: PlaybackViewModel, takePreview: TakePreviewViewModel, recording: RecordingViewModel) {
        self.document = document
        self.playback = playback
        self.takePreview = takePreview
        self.recording = recording
    }

    /// Reads the takes again.
    func refresh() async {
        guard let file = self.document.file else {
            self.takes = []
            self.unreadableTakes = []
            self.selection = []
            return
        }

        do {
            (self.takes, self.unreadableTakes) = try await self.cliManager.takes(file: file.url)
        } catch {
            self.takes = []
            self.unreadableTakes = []
            self.errorMessage = String(describing: error)
        }

        if self.playing == nil {
            self.selection = []
        }
    }

    // MARK: - Playing
    /// Plays a take's combined video.
    func play(take: TakeSummary) {
        self.selection = [take.id]
    }

    /// Plays one of a take's videos.
    func play(take: TakeSummary, video: TakeVideo, output: VideoOutput?) {
        self.selection = [Self.selectionID(take: take, video: video, output: output)]
    }

    func stopPlaying() {
        self.selection = []
    }

    /// Makes the style the playing take was rendered in the current style (saved to the TapCap file,
    /// like any style change), so the editor matches what's playing.
    func usePlayingStyle() {
        if let rendered = self.playing?.exportedSettings {
            self.document.use(style: rendered.style)
        }
    }

    /// The sidebar's selection for one of a take's videos: the video's path.
    static func selectionID(take: TakeSummary, video: TakeVideo, output: VideoOutput? = nil) -> String {
        return take.url(of: video, output: output).path
    }

    /// The sidebar's selection for one of a take's sizes, which plays its combined video: the size's folder.
    static func selectionID(take: TakeSummary, output: VideoOutput?) -> String {
        return Take.videoFolder(take: take.folderURL, output: output).path
    }

    /// The sidebar's selection changed: work out the take and video, and play it.
    private func selectionChanged() {
        if self.selection.isEmpty {
            let wasPlaying = self.playingID != nil
            self.playingID = nil
            self.playingVideo = .combined
            self.playingOutput = nil
            self.playback.load(folder: nil, video: .combined)
            self.takePreview.load(folder: nil)
            self.recording.show(take: nil)

            if wasPlaying {
                self.playingChanged?(nil)
            }

            return
        }

        // Several selected: they're for acting on together; what's playing stays.
        guard self.selection.count == 1, let selected = self.selection.first else {
            return
        }

        let takeID = self.takeID(of: selected)
        let video = TakeVideo.allCases.first { video in
            return takeID != selected && video.fileName == URL(fileURLWithPath: selected).lastPathComponent
        }
        let output = VideoOutput.allCases.first { output in
            return selected.hasPrefix(Take.videoFolder(take: URL(fileURLWithPath: takeID), output: output).path)
        }

        let isOtherTake = takeID != self.playingID
        self.playingID = takeID
        self.playingVideo = video ?? .combined
        self.playingOutput = output
        self.playback.load(folder: URL(fileURLWithPath: takeID), video: self.playingVideo, output: output)
        self.takePreview.load(folder: URL(fileURLWithPath: takeID))

        // Another of the same take's videos keeps the drawer, and the center, as they are.
        if isOtherTake {
            self.recording.show(take: self.playing)
            self.playingChanged?(takeID)
        }
    }

    /// The take something selected belongs to: itself, or the take whose size or video it is.
    private func takeID(of selected: String) -> String {
        let take = self.takes.first { take in
            return take.id == selected || selected.hasPrefix(take.id + "/")
        }

        return take?.id ?? selected
    }

    // MARK: - Rendering
    /// Renders the playing take again in the current style.
    func render() {
        if let folder = self.playingID {
            self.recording.render(take: folder)
        }
    }

    /// Renders a take (playing it, so the result is seen).
    func render(take: TakeSummary) {
        if self.playingID != take.id {
            self.play(take: take)
        }

        self.render()
    }

    // MARK: - After a take or a render
    /// A take is over: shows it in the list, and plays it.
    func takeEnded(folder: URL?) async {
        await self.refresh()

        if let folder {
            self.selection = [folder.path]
        }
    }

    /// Lists the takes again, and selects the newest if none is.
    func selectNewestIfNone() async {
        await self.refresh()

        if self.playing == nil, let newest = self.takes.first {
            self.selection = [newest.id]
        }
    }

    /// A render has replaced the playing take's videos.
    func renderEnded() async {
        await self.refresh()

        // The size playing isn't made any more: back to the original.
        if let playing = self.playing, let output = self.playingOutput, !playing.outputs.contains(output) {
            self.play(take: playing)
        } else {
            self.playback.reload()
        }
    }

    // MARK: - Copies
    /// A take's copies, oldest first. A copy has none: a copy of it is another of the original's.
    func copies(of take: TakeSummary) -> [TakeSummary] {
        guard take.copyNumber == nil else {
            return []
        }

        return self.takes.filter { other in
            return other.copyNumber != nil && other.recordingStart == take.recordingStart
        }
    }

    /// The style a take was rendered in, "Disc, Pop · #FF0000 · Ripple", or that it hasn't been. Nil if it has, but
    /// its style wasn't saved.
    func styleTitle(of take: TakeSummary) -> String? {
        guard take.isExported else {
            return String(localized: .takeNotRendered)
        }

        guard let style = take.exportedSettings?.style else {
            return nil
        }

        let customPreset = self.customPresets().first { preset in
            return preset.id == style.customPresetID
        }
        let builtInName = style.startingPreset.map { preset in
            return String(localized: .core(name: preset.name))
        }
        let look = [style.indicator.localizedTitle, customPreset?.name ?? builtInName].compactMap { name in
            return name
        }.joined(separator: ", ")

        let effects = Effect.allCases.filter { effect in
            return style.isOn(effect: effect)
        }.map(\.localizedTitle)

        return ([look] + (style.usesColor ? [style.color] : []) + effects).joined(separator: " · ")
    }

    // MARK: - The sidebar's menus
    func setExpanded(take: TakeSummary, expanded: Bool) {
        if expanded {
            self.expandedTakes.insert(take.id)
        } else {
            self.expandedTakes.remove(take.id)
        }
    }

    /// Shows a take's folder, or one of its videos, in the Finder.
    func showInFinder(url: URL) {
        self.finderManager.show(url: url)
    }

    /// Opens a video in its default app.
    func open(url: URL) {
        self.finderManager.open(url: url)
    }

    func copyPath(of url: URL) {
        self.finderManager.copyPath(of: url)
    }

    // MARK: - Moving to the Trash
    /// What a take's Move to Trash acts on: every selected take when it's one of several
    /// selected, otherwise just it.
    func takesToDelete(from take: TakeSummary) -> [TakeSummary] {
        let selected = self.selectedTakes

        return selected.count > 1 && selected.contains(take) ? selected : [take]
    }

    /// The Delete key: moves the selected takes to the Trash.
    func deleteSelectedTakes() async {
        await self.delete(takes: self.selectedTakes)
    }

    func delete(takes: [TakeSummary]) async {
        guard !takes.isEmpty, self.canChangeTakes else {
            return
        }

        // Playback holds the recording open, so let go of it first.
        self.stopPlaying()

        await self.delete(folders: takes.map { take in
            return take.folder
        })
    }

    /// Makes a copy of a take, with its recording, touches, and videos, and selects it. Rendered again in another
    /// style, it leaves the original as it was.
    func duplicate(take: TakeSummary) async {
        guard self.canChangeTakes else {
            return
        }

        do {
            let copy = try await self.finderManager.duplicate(folder: take.folderURL)
            await self.refresh()

            // The copy is listed under the original, which may be closed.
            let original = self.originalTakes.first { other in
                return other.recordingStart == take.recordingStart
            }

            if let original {
                self.setExpanded(take: original, expanded: true)
            }

            self.selection = [copy.path]

            self.undoManager?.registerUndo(withTarget: self) { target in
                Task {
                    target.stopPlaying()
                    await target.delete(folders: [copy.path])
                }
            }

            self.undoManager?.setActionName(String(localized: .takeDuplicate))
        } catch {
            self.errorMessage = String(localized: .takeErrorDuplicate(reason: error.localizedDescription))
        }
    }

    /// Moves a take that can't be read to the Trash.
    func delete(unreadable take: UnreadableTake) async {
        await self.delete(folders: [take.folder.path])
    }

    private func delete(folders: [String]) async {
        guard self.canChangeTakes else {
            return
        }

        do {
            let trashed = try await self.cliManager.delete(takes: folders)
            self.undoManager?.registerUndo(withTarget: self) { target in
                target.putBack(takes: trashed)
            }

            self.undoManager?.setActionName(String(localized: trashed.count == 1 ? .takeMoveToTrash : .takesMoveToTrash(count: trashed.count)))
        } catch {
            self.errorMessage = String(describing: error)
        }

        await self.refresh()
    }

    /// Undo of Move to Trash: puts the takes back where they were, selected, and makes that undoable in turn.
    private func putBack(takes trashed: [TrashedTake]) {
        do {
            for take in trashed {
                try self.finderManager.putBack(from: URL(fileURLWithPath: take.trashed), to: URL(fileURLWithPath: take.folder))
            }
        } catch {
            self.errorMessage = String(localized: .takeErrorPutBack(reason: error.localizedDescription))
        }

        self.undoManager?.registerUndo(withTarget: self) { target in
            Task {
                await target.delete(folders: trashed.map(\.folder))
            }
        }

        self.undoManager?.setActionName(String(localized: trashed.count == 1 ? .takeMoveToTrash : .takesMoveToTrash(count: trashed.count)))

        Task {
            await self.refresh()
            self.selection = Set(trashed.map(\.folder))
        }
    }
}
