#if canImport(VLCKit)

import Foundation
import VLCKit

@MainActor
final class SubtitleManager: ObservableObject {
    @Published var availableSubtitles: [SubtitleTrack] = []
    @Published var activeSubtitle: SubtitleTrack?
    @Published var isSubtitlesEnabled = true

    private weak var mediaPlayer: VLCMediaPlayer?
    private let subtitleService = SubtitleService.shared

    init(mediaPlayer: VLCMediaPlayer) {
        self.mediaPlayer = mediaPlayer
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(mediaPlayerStateChanged),
            name: Notification.Name(rawValue: VLCMediaPlayerStateChanged),
            object: mediaPlayer
        )
    }

    deinit { NotificationCenter.default.removeObserver(self) }

    func refreshEmbeddedSubtitles() {
        guard let player = mediaPlayer else { return }
        let tracks = player.trackDescriptions(for: .subtitle)
        availableSubtitles = tracks.map {
            SubtitleTrack(id: $0.id, name: $0.name, isEmbedded: true, language: nil)
        }
    }

    func selectSubtitleTrack(_ track: SubtitleTrack) {
        guard let player = mediaPlayer else { return }
        if track.isEmbedded {
            let index = player.trackDescriptions(for: .subtitle).firstIndex { $0.id == track.id } ?? -1
            player.currentVideoSubTitleIndex = Int32(index)
        }
        activeSubtitle = track
    }

    func disableSubtitles() {
        mediaPlayer?.currentVideoSubTitleIndex = -1
        isSubtitlesEnabled = false
        activeSubtitle = nil
    }

    func enableSubtitles() { isSubtitlesEnabled = true }

    func loadExternalSubtitle(fileURL: URL) {
        guard let player = mediaPlayer else { return }
        player.addPlaybackSlave(VLCMediaPlaybackSlave(type: .subtitle, uri: fileURL), enforce: true)
        refreshEmbeddedSubtitles()
    }

    func autoMatchLocalSubtitle(videoURL: URL) {
        let videoName = videoURL.deletingPathExtension().lastPathComponent
        let videoDir = videoURL.deletingPathExtension().deletingLastPathComponent()
        for ext in ["srt", "ass", "ssa"] {
            let subtitleURL = videoDir.appendingPathComponent("\(videoName).\(ext)")
            if FileManager.default.fileExists(atPath: subtitleURL.path) {
                loadExternalSubtitle(fileURL: subtitleURL)
                return
            }
        }
    }

    func searchOnlineSubtitles(mediaName: String, year: String?, language: String = "zh") async throws -> [SubtitleEntry] {
        try await subtitleService.searchSubtitles(name: mediaName, year: year, language: language)
    }

    func downloadAndLoadSubtitle(_ entry: SubtitleEntry) async throws {
        let fileURL = try await subtitleService.downloadSubtitle(entry)
        loadExternalSubtitle(fileURL: fileURL)
    }

    func setSubtitleDelay(_ delay: Double) {
        mediaPlayer?.subtitleDelay = delay
    }

    @objc private func mediaPlayerStateChanged(_ notification: Notification) {
        guard let player = mediaPlayer else { return }
        if player.state == .playing {
            refreshEmbeddedSubtitles()
        } else if player.state == .stopped {
            availableSubtitles = []
            activeSubtitle = nil
        }
    }
}

#endif
