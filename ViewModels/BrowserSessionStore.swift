import Foundation
import Observation

@MainActor
@Observable
final class BrowserSessionStore {
    static let storageKey = "browser_session_snapshot"

    private let userDefaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private var pendingSaveWorkItem: DispatchWorkItem?

    private(set) var snapshot = BrowserSessionSnapshot(
        platformSessions: [],
        bookmarks: [],
        lastSelectedPlatform: nil
    )

    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        snapshot = load()
    }

    func load() -> BrowserSessionSnapshot {
        guard let data = userDefaults.data(forKey: Self.storageKey),
              let decoded = try? decoder.decode(BrowserSessionSnapshot.self, from: data) else {
            return BrowserSessionSnapshot(
                platformSessions: [],
                bookmarks: [],
                lastSelectedPlatform: nil
            )
        }
        return decoded
    }

    func replaceSnapshot(_ snapshot: BrowserSessionSnapshot) {
        self.snapshot = snapshot
        saveNow()
    }

    func toggleBookmark(title: String, url: URL, platform: MediaPlatform) {
        if let index = snapshot.bookmarks.firstIndex(where: { $0.platform == platform && $0.url == url }) {
            snapshot.bookmarks.remove(at: index)
        } else {
            snapshot.bookmarks.insert(
                BrowserBookmark(
                    id: UUID(),
                    platform: platform,
                    title: title,
                    url: url,
                    createdAt: Date()
                ),
                at: 0
            )
        }

        scheduleSave()
    }

    func saveNow() {
        guard let data = try? encoder.encode(snapshot) else { return }
        userDefaults.set(data, forKey: Self.storageKey)
    }

    func scheduleSave() {
        pendingSaveWorkItem?.cancel()

        let workItem = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                self?.saveNow()
            }
        }
        pendingSaveWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: workItem)
    }
}
