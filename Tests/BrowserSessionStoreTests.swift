import Foundation
import Testing
@testable import MediaCenter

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
}
