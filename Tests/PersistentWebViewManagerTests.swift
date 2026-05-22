import Foundation
import Testing
import WebKit
@testable import MediaCenter

private final class StubWKWebView: WKWebView {
    var stubURL: URL?
    var reloadCallCount = 0

    init() {
        super.init(frame: .zero, configuration: WKWebViewConfiguration())
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var url: URL? {
        stubURL
    }

    override func load(_ request: URLRequest) -> WKNavigation? {
        stubURL = request.url
        return nil
    }

    override func reload() -> WKNavigation? {
        reloadCallCount += 1
        return nil
    }

    override func stopLoading() {}

    override func evaluateJavaScript(
        _ javaScriptString: String,
        completionHandler: (@MainActor @Sendable (Any?, (any Error)?) -> Void)? = nil
    ) {
        completionHandler?(nil, nil)
    }
}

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

    @Test
    func bookmarkToggleReflectsCurrentPageMembership() {
        let suiteName = "PersistentWebViewManagerTests.membership.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = BrowserSessionStore(userDefaults: defaults)
        let manager = PersistentWebViewManager(sessionStore: store)
        manager.ensureTabs(for: .zhihu)
        let tabID = manager.activeTabs[.zhihu]!

        manager.recordNavigation(to: URL(string: "https://www.zhihu.com")!, for: .zhihu, tabID: tabID)
        manager.toggleBookmark(for: .zhihu, tabID: tabID)

        #expect(store.snapshot.bookmarks.count == 1)
        #expect(store.snapshot.bookmarks.first?.url == URL(string: "https://www.zhihu.com")!)
    }

    @Test
    func coordinatorDidFinishKeepsSessionHistoryInSyncWithoutDuplicates() {
        let suiteName = "PersistentWebViewManagerTests.sync.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let manager = makeIsolatedManager(named: suiteName)
        manager.ensureTabs(for: .github)
        let tabID = manager.activeTabs[.github]!
        let webView = StubWKWebView()
        manager.registerMultiTabWebView(webView, for: .github, tabID: tabID)
        let coordinator = PersistentMultiTabWebView.Coordinator(manager: manager, platform: .github, tabID: tabID)

        manager.load(URL(string: "https://github.com/features")!, for: .github, tabID: tabID)
        coordinator.webView(webView, didFinish: nil)
        webView.stubURL = URL(string: "https://github.com/explore")!
        coordinator.webView(webView, didFinish: nil)

        let sessionTab = manager.sessionTab(for: .github, tabID: tabID)!
        #expect(sessionTab.currentURL == URL(string: "https://github.com/explore")!)
        #expect(sessionTab.historyURLs.map(\.absoluteString) == [
            "https://github.com",
            "https://github.com/features",
            "https://github.com/explore"
        ])
        #expect(sessionTab.currentHistoryIndex == 2)
    }

    @Test
    func restoreSessionClearsRuntimeResidueAndFallsBackToValidActiveTab() {
        let suiteName = "PersistentWebViewManagerTests.restore.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let manager = makeIsolatedManager(named: suiteName)
        manager.ensureTabs(for: .github)
        let existingTabID = manager.activeTabs[.github]!
        _ = manager.browserState(for: .github)
        _ = manager.browserState(for: .github, tabID: existingTabID)
        manager.popupShowing = true
        manager.popupPlatform = .github
        manager.popupOriginHost = "github.com"

        let restoredTabID = UUID(uuidString: "cccccccc-cccc-cccc-cccc-cccccccccccc")!
        manager.restoreSession(
            BrowserSessionSnapshot(
                platformSessions: [
                    PersistedPlatformSession(
                        platform: .github,
                        tabs: [
                            PersistedBrowserTab(
                                id: restoredTabID,
                                platform: .github,
                                title: "Restored",
                                currentURL: URL(string: "https://github.com/restored")!,
                                historyURLs: [URL(string: "https://github.com/restored")!],
                                currentHistoryIndex: 0,
                                isPinned: false,
                                isTitleManuallyEdited: false
                            )
                        ],
                        activeTabID: UUID(uuidString: "dddddddd-dddd-dddd-dddd-dddddddddddd")!
                    )
                ],
                bookmarks: [],
                lastSelectedPlatform: .github
            )
        )

        #expect(manager.activeTabs[.github] == restoredTabID)
        #expect(manager.browserStates.isEmpty)
        #expect(manager.multiTabBrowserStates.isEmpty)
        #expect(manager.popupShowing == false)
        #expect(manager.popupPlatform == nil)
        #expect(manager.popupOriginHost == nil)
    }

    @Test
    func coordinatorWebViewDidCloseKeepsRuntimeAndSessionActiveTabInSync() {
        let suiteName = "PersistentWebViewManagerTests.popup.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let manager = makeIsolatedManager(named: suiteName)
        manager.ensureTabs(for: .github)
        let openerID = manager.activeTabs[.github]!
        let openerWebView = StubWKWebView()
        manager.registerMultiTabWebView(openerWebView, for: .github, tabID: openerID)
        _ = manager.addTab(for: .github)
        let popupID = manager.addTab(
            for: .github,
            with: URL(string: "https://github.com/login")!,
            openerTabID: openerID
        )!
        let coordinator = PersistentMultiTabWebView.Coordinator(manager: manager, platform: .github, tabID: popupID)

        #expect(manager.activeTabs[.github] == popupID)

        coordinator.webViewDidClose(StubWKWebView())

        #expect(manager.activeTabs[.github] == openerID)
        #expect(manager.sessionByPlatform[.github]?.activeTabID == openerID)
        #expect(openerWebView.reloadCallCount == 1)
    }

    @Test
    func coordinatorDidFinishMovesBackwardInExistingHistoryWithoutAppendingDuplicateURL() {
        let suiteName = "PersistentWebViewManagerTests.backForward.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let manager = makeIsolatedManager(named: suiteName)
        manager.ensureTabs(for: .github)
        let tabID = manager.activeTabs[.github]!
        let webView = StubWKWebView()
        manager.registerMultiTabWebView(webView, for: .github, tabID: tabID)
        let coordinator = PersistentMultiTabWebView.Coordinator(manager: manager, platform: .github, tabID: tabID)

        manager.recordNavigation(to: URL(string: "https://github.com/features")!, for: .github, tabID: tabID)
        manager.recordNavigation(to: URL(string: "https://github.com/explore")!, for: .github, tabID: tabID)

        webView.stubURL = URL(string: "https://github.com/features")!
        coordinator.webView(webView, didFinish: nil)

        let sessionTab = manager.sessionTab(for: .github, tabID: tabID)!
        #expect(sessionTab.historyURLs.map(\.absoluteString) == [
            "https://github.com",
            "https://github.com/features",
            "https://github.com/explore"
        ])
        #expect(sessionTab.currentHistoryIndex == 1)
        #expect(sessionTab.currentURL == URL(string: "https://github.com/features")!)
    }

    @Test
    func coordinatorDidFinishMovesForwardInExistingHistoryWithoutAppendingDuplicateURL() {
        let suiteName = "PersistentWebViewManagerTests.forward.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let manager = makeIsolatedManager(named: suiteName)
        manager.ensureTabs(for: .github)
        let tabID = manager.activeTabs[.github]!
        let webView = StubWKWebView()
        manager.registerMultiTabWebView(webView, for: .github, tabID: tabID)
        let coordinator = PersistentMultiTabWebView.Coordinator(manager: manager, platform: .github, tabID: tabID)

        manager.recordNavigation(to: URL(string: "https://github.com/features")!, for: .github, tabID: tabID)
        manager.recordNavigation(to: URL(string: "https://github.com/explore")!, for: .github, tabID: tabID)
        manager.stepHistory(.back, for: .github, tabID: tabID)

        webView.stubURL = URL(string: "https://github.com/explore")!
        coordinator.webView(webView, didFinish: nil)

        let sessionTab = manager.sessionTab(for: .github, tabID: tabID)!
        #expect(sessionTab.historyURLs.map(\.absoluteString) == [
            "https://github.com",
            "https://github.com/features",
            "https://github.com/explore"
        ])
        #expect(sessionTab.currentHistoryIndex == 2)
        #expect(sessionTab.currentURL == URL(string: "https://github.com/explore")!)
    }

    @Test
    func coordinatorDidFinishClosesPopupTabWhenZhihuNavigationCompletes() {
        let suiteName = "PersistentWebViewManagerTests.zhihuPopup.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let manager = makeIsolatedManager(named: suiteName)
        manager.ensureTabs(for: .github)
        let openerID = manager.activeTabs[.github]!
        let openerWebView = StubWKWebView()
        manager.registerMultiTabWebView(openerWebView, for: .github, tabID: openerID)

        let popupID = manager.addTab(
            for: .github,
            with: URL(string: "https://www.zhihu.com/signin")!,
            openerTabID: openerID
        )!
        let popupWebView = StubWKWebView()
        popupWebView.stubURL = URL(string: "https://www.zhihu.com/people/example")!
        manager.registerMultiTabWebView(popupWebView, for: .github, tabID: popupID)
        let coordinator = PersistentMultiTabWebView.Coordinator(manager: manager, platform: .github, tabID: popupID)

        #expect(manager.activeTabs[.github] == popupID)

        coordinator.webView(popupWebView, didFinish: nil)

        #expect(manager.activeTabs[.github] == openerID)
        #expect(manager.sessionByPlatform[.github]?.activeTabID == openerID)
        #expect(manager.tabGroups[.github]?.contains(where: { $0.id == popupID }) == false)
        #expect(openerWebView.reloadCallCount == 1)
    }
}
