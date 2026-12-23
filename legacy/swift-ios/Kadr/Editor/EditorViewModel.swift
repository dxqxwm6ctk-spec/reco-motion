import Foundation
import AVFoundation
import SwiftUI

/// Holds the project being edited, builds the playable composition and applies edits.
@MainActor
final class EditorViewModel: ObservableObject {
    @Published private(set) var project: Project
    @Published private(set) var currentTime: Double = 0
    @Published private(set) var isPlaying = false
    @Published private(set) var canUndo = false
    @Published private(set) var canRedo = false

    @Published var selectedClipID: VideoClip.ID?
    @Published var pixelsPerSecond: CGFloat = 64
    @Published var editingText: TextItem?
    @Published var isImportingAudio = false
    @Published var showComingSoon = false

    private(set) var pendingAudioKind: AudioKind = .music

    let player = AVPlayer()
    private var timeObserver: Any?
    private var isScrubbing = false
    private var undoStack: [Project] = []
    private var redoStack: [Project] = []
    private var rebuildTask: Task<Void, Never>?

    init(project: Project) {
        self.project = project
        addTimeObserver()
    }

    var duration: Double { project.duration }

    var selectedClip: VideoClip? {
        guard let id = selectedClipID else { return nil }
        return project.clips.first { $0.id == id }
    }

    var visibleTexts: [TextItem] { project.texts.filter { $0.isVisible(at: currentTime) } }
    var visibleCaptions: [TextItem] { project.captions.filter { $0.isVisible(at: currentTime) } }

    // MARK: Composition

    /// Rebuilds the AVComposition from the project and keeps the playhead where it was.
    func rebuild() async {
        let keepTime = currentTime
        let composition = AVMutableComposition()

        guard let videoTrack = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else { return }
        let clipAudioTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)

        var cursor = CMTime.zero
        var transformApplied = false

        for clip in project.clips {
            let asset = AVURLAsset(url: MediaLibrary.url(for: clip.fileName))
            let range = CMTimeRange(
                start: CMTime(seconds: clip.sourceStart, preferredTimescale: 600),
                end: CMTime(seconds: clip.sourceEnd, preferredTimescale: 600)
            )
            if let source = (try? await asset.loadTracks(withMediaType: .video))?.first {
                try? videoTrack.insertTimeRange(range, of: source, at: cursor)
                if !transformApplied, let transform = try? await source.load(.preferredTransform) {
                    // TODO: mixed orientations need an AVVideoComposition per clip.
                    videoTrack.preferredTransform = transform
                    transformApplied = true
                }
            }
            if let sourceAudio = (try? await asset.loadTracks(withMediaType: .audio))?.first {
                try? clipAudioTrack?.insertTimeRange(range, of: sourceAudio, at: cursor)
            }
            cursor = cursor + range.duration
        }

        let total = project.duration
        for item in project.audio {
            let asset = AVURLAsset(url: MediaLibrary.url(for: item.fileName))
            let length = min(item.duration, total - item.start)
            guard
                length > 0,
                let source = (try? await asset.loadTracks(withMediaType: .audio))?.first,
                let track = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
            else { continue }
            let range = CMTimeRange(start: .zero, duration: CMTime(seconds: length, preferredTimescale: 600))
            try? track.insertTimeRange(range, of: source, at: CMTime(seconds: item.start, preferredTimescale: 600))
        }

        player.replaceCurrentItem(with: AVPlayerItem(asset: composition))
        seek(to: min(keepTime, max(0, total - 0.01)))
    }

    private func scheduleRebuild() {
        rebuildTask?.cancel()
        rebuildTask = Task { [weak self] in
            await self?.rebuild()
        }
    }

    // MARK: Playback

    private func addTimeObserver() {
        let interval = CMTime(value: 1, timescale: 30)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            MainActor.assumeIsolated {
                guard let self, !self.isScrubbing else { return }
                let seconds = time.seconds
                if seconds.isFinite { self.currentTime = seconds }
                if self.isPlaying, self.currentTime >= self.duration - 0.02 {
                    self.player.pause()
                    self.isPlaying = false
                }
            }
        }
    }

    func tearDown() {
        player.pause()
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        timeObserver = nil
    }

    func togglePlay() {
        if isPlaying {
            pause()
        } else {
            if currentTime >= duration - 0.05 { seek(to: 0) }
            player.play()
            isPlaying = true
        }
    }

    func pause() {
        player.pause()
        isPlaying = false
    }

    func seek(to seconds: Double) {
        let clamped = min(max(0, seconds), max(0, duration))
        currentTime = clamped
        player.seek(
            to: CMTime(seconds: clamped, preferredTimescale: 600),
            toleranceBefore: .zero,
            toleranceAfter: .zero
        )
    }

    func beginScrub() {
        pause()
        isScrubbing = true
    }

    func scrub(to seconds: Double) {
        seek(to: seconds)
    }

    func endScrub() {
        isScrubbing = false
    }

    // MARK: Editing

    private func edit(rebuildPlayer: Bool = true, _ change: (inout Project) -> Void) {
        undoStack.append(project)
        if undoStack.count > 50 { undoStack.removeFirst() }
        redoStack.removeAll()
        change(&project)
        refreshUndoState()
        if rebuildPlayer { scheduleRebuild() }
    }

    func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(project)
        project = previous
        selectedClipID = nil
        refreshUndoState()
        scheduleRebuild()
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(project)
        project = next
        selectedClipID = nil
        refreshUndoState()
        scheduleRebuild()
    }

    private func refreshUndoState() {
        canUndo = !undoStack.isEmpty
        canRedo = !redoStack.isEmpty
    }

    func select(_ clip: VideoClip) {
        selectedClipID = (selectedClipID == clip.id) ? nil : clip.id
    }

    func selectClipUnderPlayhead() {
        guard let index = project.clipIndex(at: currentTime) else { return }
        selectedClipID = project.clips[index].id
    }

    /// Splits the clip under the playhead into two clips.
    func splitAtPlayhead() {
        guard let index = project.clipIndex(at: currentTime) else { return }
        let start = project.clipStarts[index]
        let clip = project.clips[index]
        let offset = currentTime - start
        guard offset > 0.1, offset < clip.duration - 0.1 else { return }

        edit { project in
            var first = clip
            var second = clip
            second.id = UUID()
            first.sourceEnd = clip.sourceStart + offset
            second.sourceStart = clip.sourceStart + offset
            project.clips[index] = first
            project.clips.insert(second, at: index + 1)
        }
        selectedClipID = nil
    }

    /// Adds imported videos to the end of the main track.
    func appendClips(fileNames: [String]) async {
        var newClips: [VideoClip] = []
        for name in fileNames {
            let asset = AVURLAsset(url: MediaLibrary.url(for: name))
            let seconds = (try? await asset.load(.duration))?.seconds ?? 0
            if seconds.isFinite, seconds > 0 {
                newClips.append(VideoClip(fileName: name, sourceStart: 0, sourceEnd: seconds))
            }
        }
        guard !newClips.isEmpty else { return }
        edit { project in
            project.clips.append(contentsOf: newClips)
        }
    }

    func deleteSelectedClip() {
        guard let id = selectedClipID else { return }
        edit { project in
            project.clips.removeAll { $0.id == id }
        }
        selectedClipID = nil
    }

    // MARK: Text

    func addText() {
        let item = TextItem(
            text: String(localized: "Text"),
            start: currentTime,
            duration: min(3, max(0.5, duration - currentTime))
        )
        edit(rebuildPlayer: false) { project in
            project.texts.append(item)
        }
        editingText = item
    }

    func updateText(_ item: TextItem) {
        guard let index = project.texts.firstIndex(where: { $0.id == item.id }) else { return }
        edit(rebuildPlayer: false) { project in
            project.texts[index] = item
        }
    }

    func deleteText(_ item: TextItem) {
        edit(rebuildPlayer: false) { project in
            project.texts.removeAll { $0.id == item.id }
        }
    }

    // MARK: Audio

    func requestAudio(_ kind: AudioKind) {
        pendingAudioKind = kind
        isImportingAudio = true
    }

    func handleAudioImport(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else { return }
        let kind = pendingAudioKind
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        guard let fileName = try? MediaLibrary.importFile(from: url) else { return }
        let name = url.deletingPathExtension().lastPathComponent
        let start = currentTime

        Task {
            let asset = AVURLAsset(url: MediaLibrary.url(for: fileName))
            let seconds = (try? await asset.load(.duration))?.seconds ?? 0
            guard seconds.isFinite, seconds > 0 else { return }
            let item = AudioItem(kind: kind, fileName: fileName, name: name, start: start, duration: seconds)
            edit { project in
                project.audio.append(item)
            }
        }
    }

    func deleteAudio(_ item: AudioItem) {
        edit { project in
            project.audio.removeAll { $0.id == item.id }
        }
    }
}
