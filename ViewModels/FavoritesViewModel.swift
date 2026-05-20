import Foundation
import Observation

struct FavoriteEntry: Identifiable, Codable {
    var id = UUID()
    var mediaId: String
    var name: String
    var cover: String
    var type: String?
    var sourceKey: String
    var addedAt: Date

    enum CodingKeys: String, CodingKey {
        case mediaId, name, cover, type, sourceKey, addedAt
    }
}

struct HistoryEntry: Identifiable, Codable {
    var id = UUID()
    var mediaId: String
    var name: String
    var cover: String
    var episodeName: String
    var episodeUrl: String
    var sourceKey: String
    var playedAt: Date
    var currentTime: Double = 0
    var totalTime: Double = 0

    enum CodingKeys: String, CodingKey {
        case mediaId, name, cover, episodeName, episodeUrl, sourceKey, playedAt, currentTime, totalTime
    }
}

struct ProgressEntry: Codable {
    var mediaId: String
    var currentTime: Double
    var totalTime: Double
    var updatedAt: Date
}

@MainActor
@Observable
final class FavoritesViewModel {
    var favorites: [FavoriteEntry] = []
    var history: [HistoryEntry] = []
    var playbackProgress: [ProgressEntry] = []

    private let favoritesKey = "favorites_data"
    private let historyKey = "history_data"
    private let progressKey = "progress_data"
    private var maxHistoryCount: Int { UserDefaults.standard.integer(forKey: "maxHistoryCount") }

    init() { loadAll() }

    func loadAll() {
        loadFavorites()
        loadHistory()
        loadProgress()
    }

    func addFavorite(_ item: MediaItem) {
        guard !favorites.contains(where: { $0.mediaId == item.id }) else { return }
        let fav = FavoriteEntry(
            mediaId: item.id, name: item.name, cover: item.cover,
            type: item.type, sourceKey: item.sourceKey, addedAt: Date()
        )
        favorites.insert(fav, at: 0)
        saveFavorites()
    }

    func removeFavorite(_ entry: FavoriteEntry) {
        favorites.removeAll { $0.mediaId == entry.mediaId }
        saveFavorites()
    }

    private func loadFavorites() {
        guard let data = UserDefaults.standard.data(forKey: favoritesKey),
              let decoded = try? JSONDecoder().decode([FavoriteEntry].self, from: data) else { return }
        favorites = decoded
    }

    private func saveFavorites() {
        guard let data = try? JSONEncoder().encode(favorites) else { return }
        UserDefaults.standard.set(data, forKey: favoritesKey)
    }

    func addHistory(mediaId: String, name: String, cover: String,
                    episodeName: String, episodeUrl: String, sourceKey: String,
                    currentTime: Double = 0, totalTime: Double = 0) {
        // Remove duplicates: same mediaId OR same name (different sources may use different IDs)
        history.removeAll { $0.mediaId == mediaId || $0.name == name }
        let entry = HistoryEntry(
            mediaId: mediaId, name: name, cover: cover,
            episodeName: episodeName, episodeUrl: episodeUrl,
            sourceKey: sourceKey, playedAt: Date(),
            currentTime: currentTime, totalTime: totalTime
        )
        history.insert(entry, at: 0)
        if history.count > maxHistoryCount { history = Array(history.prefix(maxHistoryCount)) }
        saveHistory()
    }

    private func loadHistory() {
        guard let data = UserDefaults.standard.data(forKey: historyKey),
              let decoded = try? JSONDecoder().decode([HistoryEntry].self, from: data) else { return }
        history = decoded
    }

    func removeHistoryEntry(_ entry: HistoryEntry) {
        history.removeAll { $0.id == entry.id }
        saveHistory()
    }

    func clearHistory() {
        history.removeAll()
        saveHistory()
    }

    private func saveHistory() {
        guard let data = try? JSONEncoder().encode(history) else { return }
        UserDefaults.standard.set(data, forKey: historyKey)
    }

    func saveProgress(mediaId: String, currentTime: Double, totalTime: Double) {
        if let idx = playbackProgress.firstIndex(where: { $0.mediaId == mediaId }) {
            playbackProgress[idx].currentTime = currentTime
            playbackProgress[idx].totalTime = totalTime
            playbackProgress[idx].updatedAt = Date()
        } else {
            playbackProgress.append(ProgressEntry(mediaId: mediaId, currentTime: currentTime, totalTime: totalTime, updatedAt: Date()))
        }
        saveProgressToDisk()
    }

    func getProgress(mediaId: String) -> ProgressEntry? {
        playbackProgress.first { $0.mediaId == mediaId }
    }

    private func loadProgress() {
        guard let data = UserDefaults.standard.data(forKey: progressKey),
              let decoded = try? JSONDecoder().decode([ProgressEntry].self, from: data) else { return }
        playbackProgress = decoded
    }

    private func saveProgressToDisk() {
        guard let data = try? JSONEncoder().encode(playbackProgress) else { return }
        UserDefaults.standard.set(data, forKey: progressKey)
    }

    func updateHistoryProgress(mediaId: String, currentTime: Double, totalTime: Double) {
        guard let idx = history.firstIndex(where: { $0.mediaId == mediaId }) else { return }
        history[idx].currentTime = currentTime
        history[idx].totalTime = totalTime
        history[idx].playedAt = Date()
        saveHistory()
    }

    // MARK: - Preferred Source (remember last successful source)

    private var preferredSources: [String: String] = [:]
    private let preferredSourcesKey = "preferred_sources_data"

    func savePreferredSource(mediaId: String, episodeNumber: Int, sourceKey: String) {
        loadPreferredSources()
        let key = episodeNumber > 0 ? "\(mediaId):\(episodeNumber)" : mediaId
        preferredSources[key] = sourceKey
        guard let data = try? JSONEncoder().encode(preferredSources) else { return }
        UserDefaults.standard.set(data, forKey: preferredSourcesKey)
        AppLogger.log("Saved preferred source: \(key) -> \(sourceKey)")
    }

    func getPreferredSource(mediaId: String, episodeNumber: Int = 0) -> String? {
        loadPreferredSources()
        // Try per-episode key first
        if episodeNumber > 0, let val = preferredSources["\(mediaId):\(episodeNumber)"] {
            return val
        }
        // Fallback to media-level (backward compatible)
        return preferredSources[mediaId]
    }

    private func loadPreferredSources() {
        if !preferredSources.isEmpty { return }
        guard let data = UserDefaults.standard.data(forKey: preferredSourcesKey),
              let decoded = try? JSONDecoder().decode([String: String].self, from: data) else { return }
        preferredSources = decoded
    }
}
