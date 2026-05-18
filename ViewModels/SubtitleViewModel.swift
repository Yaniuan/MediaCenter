import Foundation
import Observation

@MainActor
@Observable
final class SubtitleViewModel {
    var availableTracks: [SubtitleTrack] = []
    var activeTrack: SubtitleTrack?
    var isEnabled = true
    var fontSize: CGFloat = 18
    var delay: Double = 0.0
    var position: SubtitlePosition = .bottom
    var onlineResults: [SubtitleEntry] = []
    var isSearchingOnline = false
    var searchError: String?

    private let subtitleService = SubtitleService.shared

    func searchOnlineSubtitles(name: String, year: String?) async {
        isSearchingOnline = true
        searchError = nil
        defer { isSearchingOnline = false }

        do {
            onlineResults = try await subtitleService.searchSubtitles(
                name: name,
                year: year,
                language: "zh"
            )
        } catch {
            searchError = error.localizedDescription
        }
    }

    func downloadSubtitle(_ entry: SubtitleEntry) async -> URL? {
        do {
            return try await subtitleService.downloadSubtitle(entry)
        } catch {
            searchError = error.localizedDescription
            return nil
        }
    }

    func adjustDelay(by seconds: Double) {
        delay = max(-5, min(5, delay + seconds))
    }

    func resetDelay() {
        delay = 0
    }
}
