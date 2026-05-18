#if !canImport(VLCKit)

import Foundation

@MainActor
final class SubtitleManager: ObservableObject {
    @Published var availableSubtitles: [SubtitleTrack] = []
    @Published var activeSubtitle: SubtitleTrack?
    @Published var isSubtitlesEnabled = true

    private let subtitleService = SubtitleService.shared

    init(mediaPlayer: AnyObject? = nil) {}

    func refreshEmbeddedSubtitles() {}
    func selectSubtitleTrack(_ track: SubtitleTrack) {}
    func disableSubtitles() {}
    func enableSubtitles() {}
    func loadExternalSubtitle(fileURL: URL) {}
    func autoMatchLocalSubtitle(videoURL: URL) {}
    func setSubtitleDelay(_ delay: Double) {}

    func searchOnlineSubtitles(mediaName: String, year: String?, language: String = "zh") async throws -> [SubtitleEntry] {
        try await subtitleService.searchSubtitles(name: mediaName, year: year, language: language)
    }

    func downloadAndLoadSubtitle(_ entry: SubtitleEntry) async throws {
        _ = try await subtitleService.downloadSubtitle(entry)
    }
}

#endif
