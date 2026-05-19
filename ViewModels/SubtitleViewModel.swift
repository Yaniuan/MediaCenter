import Foundation
import Observation

@MainActor
@Observable
final class SubtitleViewModel {
    // Subtitle data
    var cues: [SubtitleCue] = []
    var currentCue: SubtitleCue?
    var isEnabled = true
    var loadedFileName: String?

    // Style
    var fontSize: CGFloat = 18
    var delay: Double = 0.0
    var position: SubtitlePosition = .bottom

    // Online search
    var onlineResults: [SubtitleEntry] = []
    var isSearchingOnline = false
    var searchError: String?
    var mediaName: String = ""
    var mediaYear: String?

    // Legacy (for backward compat with SubtitlePanelView tabs)
    var availableTracks: [SubtitleTrack] = []
    var activeTrack: SubtitleTrack?

    private let subtitleService = SubtitleService.shared

    // MARK: - Time Update

    func updateCurrentTime(_ time: TimeInterval) {
        guard !cues.isEmpty else { return }
        let adjustedTime = time - delay
        currentCue = SRTParser.findCue(at: adjustedTime, in: cues)
    }

    // MARK: - Load Subtitles

    func loadSubtitles(from url: URL) throws {
        let content = try String(contentsOf: url, encoding: .utf8)
        cues = SRTParser.parse(content)
        loadedFileName = url.lastPathComponent
        isEnabled = true
        AppLogger.log("Loaded \(cues.count) cues from \(url.lastPathComponent)")
    }

    func loadSubtitles(from data: Data) throws {
        guard let content = String(data: data, encoding: .utf8) else {
            throw SubtitleLoadError.invalidEncoding
        }
        cues = SRTParser.parse(content)
        isEnabled = true
    }

    func clearSubtitles() {
        cues = []
        currentCue = nil
        loadedFileName = nil
    }

    func toggleEnabled() {
        isEnabled.toggle()
    }

    // MARK: - Online Search

    func searchOnlineSubtitles(name: String, year: String?) async {
        mediaName = name
        mediaYear = year
        isSearchingOnline = true
        searchError = nil
        onlineResults = []
        defer { isSearchingOnline = false }

        do {
            onlineResults = try await subtitleService.searchSubtitles(
                name: name,
                year: year,
                language: UserDefaults.standard.string(forKey: "defaultSubtitleLanguage") ?? "zh"
            )
        } catch {
            searchError = error.localizedDescription
            AppLogger.log("Subtitle search error: \(error)")
        }
    }

    func downloadAndLoadSubtitle(_ entry: SubtitleEntry) async {
        do {
            let fileURL = try await subtitleService.downloadSubtitle(entry)
            try loadSubtitles(from: fileURL)
            onlineResults = []
        } catch {
            searchError = "下载失败: \(error.localizedDescription)"
            AppLogger.log("Subtitle download error: \(error)")
        }
    }

    // MARK: - Style

    func adjustDelay(by seconds: Double) {
        delay = max(-5, min(5, delay + seconds))
        // Force re-evaluate current cue
        // currentCue will update on next time update
    }

    func resetDelay() {
        delay = 0
    }
}

enum SubtitleLoadError: LocalizedError {
    case invalidEncoding

    var errorDescription: String? {
        switch self {
        case .invalidEncoding: return "字幕文件编码无效"
        }
    }
}
