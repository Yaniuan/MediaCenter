import Foundation
import Testing
@testable import MediaCenter

@MainActor
struct PersistentWebViewManagerTests {
    private func isolatedStore(named suiteName: String) -> BrowserSessionStore {
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return BrowserSessionStore(userDefaults: defaults)
    }

    private func makeIsolatedManager(named suiteName: String) -> PersistentWebViewManager {
        PersistentWebViewManager(sessionStore: isolatedStore(named: suiteName))
    }

    @Test
    func testAutomaticTitleUpdatesTabUntilManualRename() {
        let suiteName = "PersistentWebViewManagerTests.autoTitle.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let manager = makeIsolatedManager(named: suiteName)
        manager.ensureTabs(for: .github)
        let tabID = manager.activeTabs[.github]!

        manager.updateTabTitle(tabID, platform: .github, to: "GitHub")

        #expect(manager.tabGroups[.github]?.first?.title == "GitHub")
    }

    @Test
    func testManualRenamePreventsAutomaticTitleOverwrite() {
        let suiteName = "PersistentWebViewManagerTests.manualRename.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let manager = makeIsolatedManager(named: suiteName)
        manager.ensureTabs(for: .github)
        let tabID = manager.activeTabs[.github]!

        manager.renameTab(tabID, platform: .github, to: "我的 GitHub")
        manager.updateTabTitle(tabID, platform: .github, to: "GitHub")

        #expect(manager.tabGroups[.github]?.first?.title == "我的 GitHub")
    }

    @Test
    func testDuplicateTabCopiesURLTitleAndActivatesCopy() {
        let suiteName = "PersistentWebViewManagerTests.duplicate.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let manager = makeIsolatedManager(named: suiteName)
        manager.ensureTabs(for: .github)
        let tabID = manager.activeTabs[.github]!

        manager.browserState(for: .github, tabID: tabID).currentURL = URL(string: "https://github.com/explore")!
        manager.updateTabTitle(tabID, platform: .github, to: "GitHub")
        let duplicatedID = manager.duplicateTab(tabID, platform: .github)

        #expect(duplicatedID != nil)
        #expect(manager.tabGroups[.github]?.count == 2)
        #expect(manager.activeTabs[.github] == duplicatedID)
        #expect(manager.tabGroups[.github]?.last?.url == URL(string: "https://github.com/explore")!)
        #expect(manager.tabGroups[.github]?.last?.title == "GitHub")
    }

    @Test
    func testMoveTabReordersOnlyWithinPlatform() {
        let suiteName = "PersistentWebViewManagerTests.move.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let manager = makeIsolatedManager(named: suiteName)
        manager.ensureTabs(for: .github)
        let firstID = manager.activeTabs[.github]!
        let secondID = manager.addTab(for: .github)!
        let thirdID = manager.addTab(for: .github)!

        manager.moveTab(thirdID, before: firstID, platform: .github)

        #expect(manager.tabGroups[.github]?.map(\.id) == [thirdID, firstID, secondID])
    }

    @Test
    func pinTabMovesTabIntoPinnedRegionWithoutChangingRelativeOrder() {
        let suiteName = "PersistentWebViewManagerTests.pin.\(UUID().uuidString)"
        let store = isolatedStore(named: suiteName)
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }

        let manager = PersistentWebViewManager(sessionStore: store)
        manager.restoreSession(
            BrowserSessionSnapshot(
                platformSessions: [
                    PersistedPlatformSession(
                        platform: .github,
                        tabs: [
                            PersistedBrowserTab(
                                id: UUID(uuidString: "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa")!,
                                platform: .github,
                                title: "One",
                                currentURL: URL(string: "https://github.com/one")!,
                                historyURLs: [URL(string: "https://github.com/one")!],
                                currentHistoryIndex: 0,
                                isPinned: false,
                                isTitleManuallyEdited: false
                            ),
                            PersistedBrowserTab(
                                id: UUID(uuidString: "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb")!,
                                platform: .github,
                                title: "Two",
                                currentURL: URL(string: "https://github.com/two")!,
                                historyURLs: [URL(string: "https://github.com/two")!],
                                currentHistoryIndex: 0,
                                isPinned: false,
                                isTitleManuallyEdited: false
                            )
                        ],
                        activeTabID: UUID(uuidString: "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb")!
                    )
                ],
                bookmarks: [],
                lastSelectedPlatform: .github
            )
        )

        let secondID = manager.tabGroups[.github]![1].id
        manager.pinTab(secondID, platform: .github)

        #expect(manager.tabGroups[.github]?.map(\.title) == ["Two", "One"])
        #expect(manager.tabGroups[.github]?.first?.isPinned == true)
    }

    @Test
    func recordNavigationTruncatesForwardHistoryAfterGoingBack() {
        let suiteName = "PersistentWebViewManagerTests.history.\(UUID().uuidString)"
        let store = isolatedStore(named: suiteName)
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }

        let manager = PersistentWebViewManager(sessionStore: store)
        manager.ensureTabs(for: .github)
        let tabID = manager.activeTabs[.github]!

        manager.recordNavigation(to: URL(string: "https://github.com")!, for: .github, tabID: tabID)
        manager.recordNavigation(to: URL(string: "https://github.com/features")!, for: .github, tabID: tabID)
        manager.stepHistory(.back, for: .github, tabID: tabID)
        manager.recordNavigation(to: URL(string: "https://github.com/explore")!, for: .github, tabID: tabID)

        let sessionTab = manager.sessionTab(for: .github, tabID: tabID)!
        #expect(sessionTab.historyURLs.map(\.absoluteString) == [
            "https://github.com",
            "https://github.com/explore"
        ])
        #expect(sessionTab.currentHistoryIndex == 1)
    }
}
