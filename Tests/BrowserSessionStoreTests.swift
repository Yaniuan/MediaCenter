import Foundation
import Testing
@testable import MediaCenter

private func makeIsolatedDefaults(_ prefix: String) -> (defaults: UserDefaults, suiteName: String) {
    let suiteName = "\(prefix).\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defaults.removePersistentDomain(forName: suiteName)
    return (defaults, suiteName)
}

struct BrowserSessionStoreTests {
    @Test
    func snapshotRoundTripPreservesPinnedTabsBookmarksAndHistory() throws {
        let bookmarkURL = URL(string: "https://github.com")!
        let bookmarkCreatedAt = Date(timeIntervalSince1970: 1)
        let tab = PersistedBrowserTab(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!,
            platform: .github,
            title: "GitHub",
            currentURL: URL(string: "https://github.com/features")!,
            historyURLs: [
                URL(string: "https://github.com")!,
                URL(string: "https://github.com/features")!
            ],
            currentHistoryIndex: 1,
            isPinned: true,
            isTitleManuallyEdited: false
        )
        let snapshot = BrowserSessionSnapshot(
            platformSessions: [
                PersistedPlatformSession(
                    platform: .github,
                    tabs: [tab],
                    activeTabID: tab.id
                )
            ],
            bookmarks: [
                BrowserBookmark(
                    id: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!,
                    platform: .github,
                    title: "GitHub",
                    url: bookmarkURL,
                    createdAt: bookmarkCreatedAt
                )
            ],
            lastSelectedPlatform: .github
        )

        let data = try JSONEncoder().encode(snapshot)
        let decoded = try JSONDecoder().decode(BrowserSessionSnapshot.self, from: data)

        #expect(decoded.platformSessions.first?.tabs.first?.isPinned == true)
        #expect(decoded.platformSessions.first?.activeTabID == tab.id)
        #expect(decoded.platformSessions.first?.tabs.first?.currentURL == URL(string: "https://github.com/features")!)
        #expect(decoded.platformSessions.first?.tabs.first?.historyURLs == [
            URL(string: "https://github.com")!,
            URL(string: "https://github.com/features")!
        ])
        #expect(decoded.platformSessions.first?.tabs.first?.currentHistoryIndex == 1)
        #expect(decoded.platformSessions.first?.tabs.first?.isTitleManuallyEdited == false)
        #expect(decoded.platformSessions.first?.tabs.first?.historyURLs.count == 2)
        #expect(decoded.bookmarks.count == 1)
        #expect(decoded.bookmarks.first?.id == UUID(uuidString: "22222222-2222-2222-2222-222222222222")!)
        #expect(decoded.bookmarks.first?.platform == .github)
        #expect(decoded.bookmarks.first?.title == "GitHub")
        #expect(decoded.bookmarks.first?.url == bookmarkURL)
        #expect(decoded.bookmarks.first?.createdAt == bookmarkCreatedAt)
        #expect(decoded.lastSelectedPlatform == .github)
    }

    @Test
    @MainActor
    func loadSnapshotFallsBackToEmptyStateWhenStoredDataIsInvalid() {
        let (defaults, suiteName) = makeIsolatedDefaults("BrowserSessionStoreTests.invalid")
        defer { defaults.removePersistentDomain(forName: suiteName) }

        defaults.set(Data("not-json".utf8), forKey: BrowserSessionStore.storageKey)

        let store = BrowserSessionStore(userDefaults: defaults)
        let snapshot = store.load()

        #expect(snapshot.platformSessions.isEmpty)
        #expect(snapshot.bookmarks.isEmpty)
        #expect(snapshot.lastSelectedPlatform == nil)
        #expect(store.snapshot.platformSessions.isEmpty)
        #expect(store.snapshot.bookmarks.isEmpty)
        #expect(store.snapshot.lastSelectedPlatform == nil)
    }

    @Test
    @MainActor
    func addBookmarkPreventsDuplicatesForSameURLAndPlatform() {
        let (defaults, suiteName) = makeIsolatedDefaults("BrowserSessionStoreTests.bookmark")
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = BrowserSessionStore(userDefaults: defaults)

        store.replaceSnapshot(BrowserSessionSnapshot(platformSessions: [], bookmarks: [], lastSelectedPlatform: nil))
        let url = URL(string: "https://www.zhihu.com")!

        store.toggleBookmark(
            title: "Zhihu",
            url: url,
            platform: .zhihu
        )
        store.toggleBookmark(
            title: "Zhihu",
            url: url,
            platform: .zhihu
        )

        #expect(store.snapshot.bookmarks.isEmpty)
    }

    @Test
    @MainActor
    func toggleBookmarkEventuallyPersistsFinalEmptyStateAfterDebounce() async throws {
        let (defaults, suiteName) = makeIsolatedDefaults("BrowserSessionStoreTests.persist")
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = BrowserSessionStore(userDefaults: defaults)
        let url = URL(string: "https://www.zhihu.com")!

        store.replaceSnapshot(BrowserSessionSnapshot(platformSessions: [], bookmarks: [], lastSelectedPlatform: nil))
        store.toggleBookmark(title: "Zhihu", url: url, platform: .zhihu)
        store.toggleBookmark(title: "Zhihu", url: url, platform: .zhihu)

        try await Task.sleep(nanoseconds: 350_000_000)

        let data = try #require(defaults.data(forKey: BrowserSessionStore.storageKey))
        let persistedSnapshot = try data.decoded(as: BrowserSessionSnapshot.self)
        #expect(persistedSnapshot.bookmarks.isEmpty)

        let reloadedSnapshot = BrowserSessionStore(userDefaults: defaults).snapshot
        #expect(reloadedSnapshot.bookmarks.isEmpty)
    }
}

private extension Data {
    func decoded<T: Decodable>(as type: T.Type, using decoder: JSONDecoder = JSONDecoder()) throws -> T {
        try decoder.decode(T.self, from: self)
    }
}
