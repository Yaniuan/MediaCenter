import SwiftUI
import WebKit
import Combine

private let desktopChromeUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"

private let webSchemes: Set<String> = ["http", "https", "about", "data", "blob", "file"]

private func makeBrowserConfiguration() -> WKWebViewConfiguration {
    let config = WKWebViewConfiguration()

    let wkPrefs = WKPreferences()
    wkPrefs.javaScriptCanOpenWindowsAutomatically = true
    wkPrefs.isElementFullscreenEnabled = true
    config.preferences = wkPrefs

    let webpagePrefs = WKWebpagePreferences()
    webpagePrefs.allowsContentJavaScript = true
    config.defaultWebpagePreferences = webpagePrefs

    config.websiteDataStore = .default()
    config.allowsAirPlayForMediaPlayback = true
    config.mediaTypesRequiringUserActionForPlayback = []
    return config
}

private func openExternalURLIfAvailable(_ url: URL) {
    guard NSWorkspace.shared.urlForApplication(toOpen: url) != nil else { return }
    NSWorkspace.shared.open(url)
}

private func shouldRefreshOpenerAfterPopup(url: URL, platform: MediaPlatform) -> Bool {
    guard platform == .zhihu else { return false }
    let host = url.host?.lowercased() ?? ""
    let value = url.absoluteString.lowercased()
    return host.contains("weixin.qq.com")
        || host.contains("qq.com")
        || host.contains("passport")
        || value.contains("oauth")
        || value.contains("connect")
        || value.contains("wechat")
        || value.contains("weixin")
}

// MARK: - Browser State (per-WebView navigation tracking)

@MainActor
@Observable
final class BrowserState {
    var canGoBack = false
    var canGoForward = false
    var isLoading = false
    var estimatedProgress: Double = 0
    var currentURL: URL?
    var currentTitle: String = ""
    var onTitleChange: ((String) -> Void)?

    private var observations: [NSKeyValueObservation] = []
    private weak var webView: WKWebView?

    func bind(to wv: WKWebView) {
        unbind()
        webView = wv
        observations = [
            wv.observe(\.canGoBack, options: [.initial, .new]) { [weak self] w, _ in
                let value = w.canGoBack
                Task { @MainActor in self?.canGoBack = value }
            },
            wv.observe(\.canGoForward, options: [.initial, .new]) { [weak self] w, _ in
                let value = w.canGoForward
                Task { @MainActor in self?.canGoForward = value }
            },
            wv.observe(\.isLoading, options: [.initial, .new]) { [weak self] w, _ in
                let value = w.isLoading
                Task { @MainActor in self?.isLoading = value }
            },
            wv.observe(\.estimatedProgress, options: [.initial, .new]) { [weak self] w, _ in
                let value = w.estimatedProgress
                Task { @MainActor in self?.estimatedProgress = value }
            },
            wv.observe(\.url, options: [.initial, .new]) { [weak self] w, _ in
                let value = w.url
                Task { @MainActor in self?.currentURL = value }
            },
            wv.observe(\.title, options: [.initial, .new]) { [weak self] w, _ in
                let value = w.title ?? ""
                Task { @MainActor in
                    self?.currentTitle = value
                    self?.onTitleChange?(value)
                }
            }
        ]
    }

    func unbind() {
        observations.removeAll()
        webView = nil
    }

    func goBack() { webView?.goBack() }
    func goForward() { webView?.goForward() }
    func reload() { webView?.reload() }
    func stopLoading() { webView?.stopLoading() }
    func load(url: URL) { webView?.load(URLRequest(url: url)) }
}

// MARK: - Multi-tab model

enum HistoryDirection {
    case back
    case forward
}

struct PlatformTab: Identifiable, Equatable {
    let id: UUID
    var url: URL
    var title: String
    var isTitleManuallyEdited: Bool
    var isPinned: Bool

    init(
        id: UUID = UUID(),
        url: URL,
        title: String = "",
        isTitleManuallyEdited: Bool = false,
        isPinned: Bool = false
    ) {
        self.id = id
        self.url = url
        self.title = title
        self.isTitleManuallyEdited = isTitleManuallyEdited
        self.isPinned = isPinned
    }

    static func == (lhs: PlatformTab, rhs: PlatformTab) -> Bool { lhs.id == rhs.id }
}

// MARK: - Shared Manager

@MainActor
@Observable
final class PersistentWebViewManager {
    /// All web platforms are persistent — they keep their navigation state when switching tabs
    static let persistentPlatforms: Set<MediaPlatform> = [.douyin, .github, .zhihu, .bilibili, .google, .bing, .wb]
    /// Platforms that support multi-tab browsing (like Safari tabs)
    static let multiTabPlatforms: Set<MediaPlatform> = [.github, .google, .bing, .douyin, .bilibili, .zhihu, .wb]
    static let defaultURLs: [MediaPlatform: URL] = [
        .douyin: URL(string: "https://www.douyin.com")!,
        .github: URL(string: "https://github.com")!,
        .zhihu: URL(string: "https://www.zhihu.com")!,
        .bilibili: URL(string: "https://www.bilibili.com")!,
        .google: URL(string: "https://www.google.com")!,
        .bing: URL(string: "https://www.bing.com")!,
        .wb: URL(string: "https://m.weibo.cn")!,
    ]

    private let sessionStore: BrowserSessionStore
    private(set) var sessionByPlatform: [MediaPlatform: PersistedPlatformSession] = [:]

    /// Platform → array of tabs (for multi-tab platforms)
    private(set) var tabGroups: [MediaPlatform: [PlatformTab]] = [:]
    /// Platform → currently active tab id
    private(set) var activeTabs: [MediaPlatform: UUID] = [:]
    private var tabCounters: [MediaPlatform: Int] = [:]

    /// Platform → WebView (single-tab) or [tabID: WebView] (multi-tab)
    private var webViews: [MediaPlatform: NSView] = [:]
    private var multiTabWebViews: [MediaPlatform: [UUID: WKWebView]] = [:]

    /// Platform/tab → BrowserState for navigation toolbar
    private(set) var browserStates: [MediaPlatform: BrowserState] = [:]
    private(set) var multiTabBrowserStates: [MediaPlatform: [UUID: BrowserState]] = [:]
    private var popupOpeners: [UUID: (platform: MediaPlatform, openerTabID: UUID)] = [:]
    private var pendingNavigationURLs: [MediaPlatform: [UUID: URL]] = [:]

    // Popup overlay state for single-tab OAuth/login
    var popupWebView: WKWebView?
    var popupPlatform: MediaPlatform?
    var popupShowing = false
    var popupOriginHost: String?

    init(sessionStore: BrowserSessionStore? = nil) {
        let store = sessionStore ?? BrowserSessionStore()
        self.sessionStore = store
        restoreSession(store.snapshot)
    }

    func browserState(for platform: MediaPlatform) -> BrowserState {
        if let existing = browserStates[platform] { return existing }
        let state = BrowserState()
        browserStates[platform] = state
        return state
    }

    func browserState(for platform: MediaPlatform, tabID: UUID) -> BrowserState {
        var map = multiTabBrowserStates[platform] ?? [:]
        if let existing = map[tabID] { return existing }
        let state = BrowserState()
        state.onTitleChange = { [weak self] title in
            self?.updateTabTitle(tabID, platform: platform, to: title)
        }
        map[tabID] = state
        multiTabBrowserStates[platform] = map
        return state
    }


    func webView(for platform: MediaPlatform) -> WKWebView? {
        return webViews[platform] as? WKWebView
    }

    func multiTabWebView(for platform: MediaPlatform, tabID: UUID) -> WKWebView? {
        return multiTabWebViews[platform]?[tabID]
    }

    func ensureTabs(for platform: MediaPlatform) {
        guard Self.multiTabPlatforms.contains(platform) else { return }
        if tabGroups[platform] == nil, let url = Self.defaultURLs[platform] {
            var tab = PlatformTab(url: url)
            let count = (tabCounters[platform] ?? 0) + 1
            tabCounters[platform] = count
            tab.title = "标签页\(count)"
            tabGroups[platform] = [tab]
            activeTabs[platform] = tab.id
            sessionByPlatform[platform] = PersistedPlatformSession(
                platform: platform,
                tabs: [PersistedBrowserTab(
                    id: tab.id,
                    platform: platform,
                    title: tab.title,
                    currentURL: tab.url,
                    historyURLs: [tab.url],
                    currentHistoryIndex: 0,
                    isPinned: false,
                    isTitleManuallyEdited: false
                )],
                activeTabID: tab.id
            )
            persistSessionSnapshot()
        }
    }

    @discardableResult
    func addTab(for platform: MediaPlatform) -> UUID? {
        guard Self.multiTabPlatforms.contains(platform) else { return nil }
        let url = Self.defaultURLs[platform] ?? URL(string: "about:blank")!
        var tab = PlatformTab(url: url)
        let count = (tabCounters[platform] ?? 0) + 1
        tabCounters[platform] = count
        tab.title = "标签页\(count)"
        tabGroups[platform, default: []].append(tab)
        activeTabs[platform] = tab.id
        appendSessionTab(
            PersistedBrowserTab(
                id: tab.id,
                platform: platform,
                title: tab.title,
                currentURL: tab.url,
                historyURLs: [tab.url],
                currentHistoryIndex: 0,
                isPinned: false,
                isTitleManuallyEdited: false
            ),
            platform: platform,
            makeActive: true
        )
        return tab.id
    }

    @discardableResult
    func addTab(for platform: MediaPlatform, with url: URL, webView: WKWebView? = nil, openerTabID: UUID? = nil) -> UUID? {
        guard Self.multiTabPlatforms.contains(platform) else { return nil }
        var tab = PlatformTab(url: url)
        let count = (tabCounters[platform] ?? 0) + 1
        tabCounters[platform] = count
        tab.title = url.host ?? "标签页\(count)"
        tabGroups[platform, default: []].append(tab)
        activeTabs[platform] = tab.id
        appendSessionTab(
            PersistedBrowserTab(
                id: tab.id,
                platform: platform,
                title: tab.title,
                currentURL: url,
                historyURLs: [url],
                currentHistoryIndex: 0,
                isPinned: false,
                isTitleManuallyEdited: false
            ),
            platform: platform,
            makeActive: true
        )
        if let webView {
            registerMultiTabWebView(webView, for: platform, tabID: tab.id)
        }
        if let openerTabID {
            popupOpeners[tab.id] = (platform, openerTabID)
        }
        return tab.id
    }

    @discardableResult
    func duplicateTab(_ tabID: UUID, platform: MediaPlatform) -> UUID? {
        guard Self.multiTabPlatforms.contains(platform),
              let sourceTab = tabGroups[platform]?.first(where: { $0.id == tabID }) else { return nil }
        let currentURL = multiTabBrowserStates[platform]?[tabID]?.currentURL ?? sourceTab.url
        var copiedTab = PlatformTab(url: currentURL)
        copiedTab.title = sourceTab.title
        copiedTab.isTitleManuallyEdited = sourceTab.isTitleManuallyEdited
        copiedTab.isPinned = sourceTab.isPinned
        tabGroups[platform, default: []].append(copiedTab)
        activeTabs[platform] = copiedTab.id
        let sourceSessionTab = sessionTab(for: platform, tabID: tabID)
        appendSessionTab(
            PersistedBrowserTab(
                id: copiedTab.id,
                platform: platform,
                title: copiedTab.title,
                currentURL: currentURL,
                historyURLs: sourceSessionTab?.historyURLs ?? [currentURL],
                currentHistoryIndex: sourceSessionTab?.currentHistoryIndex ?? 0,
                isPinned: copiedTab.isPinned,
                isTitleManuallyEdited: copiedTab.isTitleManuallyEdited
            ),
            platform: platform,
            makeActive: true
        )
        return copiedTab.id
    }

    func moveTab(_ draggedTabID: UUID, before targetTabID: UUID, platform: MediaPlatform) {
        guard draggedTabID != targetTabID,
              var tabs = tabGroups[platform],
              let fromIndex = tabs.firstIndex(where: { $0.id == draggedTabID }),
              let targetIndex = tabs.firstIndex(where: { $0.id == targetTabID }) else { return }
        let movedTab = tabs.remove(at: fromIndex)
        let adjustedTargetIndex = fromIndex < targetIndex ? targetIndex - 1 : targetIndex
        tabs.insert(movedTab, at: adjustedTargetIndex)
        tabGroups[platform] = tabs
        reorderSessionTabs(toMatch: tabs, platform: platform)
    }

    func closeTab(_ tabID: UUID, platform: MediaPlatform) {
        guard var tabs = tabGroups[platform], tabs.count > 1 else { return }
        guard let idx = tabs.firstIndex(where: { $0.id == tabID }) else { return }
        tabs.remove(at: idx)
        if activeTabs[platform] == tabID {
            activeTabs[platform] = tabs[max(0, idx - 1)].id
        }
        tabGroups[platform] = tabs
        if var session = sessionByPlatform[platform] {
            session.tabs.removeAll { $0.id == tabID }
            if session.activeTabID == tabID {
                session.activeTabID = activeTabs[platform]
            }
            sessionByPlatform[platform] = session
            persistSessionSnapshot()
        }
        multiTabWebViews[platform]?.removeValue(forKey: tabID)
        multiTabBrowserStates[platform]?.removeValue(forKey: tabID)
        popupOpeners.removeValue(forKey: tabID)
    }

    func renameTab(_ tabID: UUID, platform: MediaPlatform, to newTitle: String) {
        guard var tabs = tabGroups[platform],
              let idx = tabs.firstIndex(where: { $0.id == tabID }) else { return }
        tabs[idx].title = newTitle
        tabs[idx].isTitleManuallyEdited = true
        tabGroups[platform] = tabs
        mutateSessionTab(platform: platform, tabID: tabID) {
            $0.title = newTitle
            $0.isTitleManuallyEdited = true
        }
    }

    func updateTabTitle(_ tabID: UUID, platform: MediaPlatform, to pageTitle: String) {
        let trimmed = pageTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              var tabs = tabGroups[platform],
              let idx = tabs.firstIndex(where: { $0.id == tabID }),
              !tabs[idx].isTitleManuallyEdited else { return }
        tabs[idx].title = trimmed
        tabGroups[platform] = tabs
        mutateSessionTab(platform: platform, tabID: tabID) {
            $0.title = trimmed
        }
    }

    func setActiveTab(_ tabID: UUID, platform: MediaPlatform) {
        pauseAllWebViews(except: platform, activeTab: tabID)
        activeTabs[platform] = tabID
        if var session = sessionByPlatform[platform] {
            session.activeTabID = tabID
            sessionByPlatform[platform] = session
            persistSessionSnapshot()
        }
    }

    func restoreSession(_ snapshot: BrowserSessionSnapshot) {
        resetRuntimeState()

        var restoredSessions: [MediaPlatform: PersistedPlatformSession] = [:]
        var restoredTabGroups: [MediaPlatform: [PlatformTab]] = [:]
        var restoredActiveTabs: [MediaPlatform: UUID] = [:]
        var restoredCounters: [MediaPlatform: Int] = [:]

        for session in snapshot.platformSessions {
            let runtimeTabs = session.tabs.map {
                PlatformTab(
                    id: $0.id,
                    url: $0.currentURL,
                    title: $0.title,
                    isTitleManuallyEdited: $0.isTitleManuallyEdited,
                    isPinned: $0.isPinned
                )
            }
            restoredTabGroups[session.platform] = runtimeTabs
            restoredCounters[session.platform] = runtimeTabs.count

            var normalizedSession = session
            let validIDs = Set(session.tabs.map(\.id))
            if let activeTabID = normalizedSession.activeTabID, !validIDs.contains(activeTabID) {
                normalizedSession.activeTabID = session.tabs.first?.id
            } else if normalizedSession.activeTabID == nil {
                normalizedSession.activeTabID = session.tabs.first?.id
            }

            restoredSessions[session.platform] = normalizedSession
            if let activeTabID = normalizedSession.activeTabID {
                restoredActiveTabs[session.platform] = activeTabID
            }
        }

        sessionByPlatform = restoredSessions
        tabGroups = restoredTabGroups
        activeTabs = restoredActiveTabs
        tabCounters = restoredCounters
        persistSessionSnapshot(
            bookmarks: snapshot.bookmarks,
            lastSelectedPlatform: snapshot.lastSelectedPlatform
        )
    }

    func pinTab(_ tabID: UUID, platform: MediaPlatform) {
        mutateRuntimeTab(platform: platform, tabID: tabID) { $0.isPinned = true }
        mutateSessionTab(platform: platform, tabID: tabID) { $0.isPinned = true }
        reorderTabsForPinnedState(platform: platform)
    }

    func unpinTab(_ tabID: UUID, platform: MediaPlatform) {
        mutateRuntimeTab(platform: platform, tabID: tabID) { $0.isPinned = false }
        mutateSessionTab(platform: platform, tabID: tabID) { $0.isPinned = false }
        reorderTabsForPinnedState(platform: platform)
    }

    func toggleBookmark(for platform: MediaPlatform, tabID: UUID) {
        guard let tab = sessionTab(for: platform, tabID: tabID) else { return }
        let bookmarkTitle = tab.title.isEmpty
            ? (tab.currentURL.host ?? tab.currentURL.absoluteString)
            : tab.title
        sessionStore.toggleBookmark(title: bookmarkTitle, url: tab.currentURL, platform: platform)
    }

    func isBookmarked(platform: MediaPlatform, tabID: UUID) -> Bool {
        guard let url = sessionTab(for: platform, tabID: tabID)?.currentURL else { return false }
        return sessionStore.snapshot.bookmarks.contains { $0.platform == platform && $0.url == url }
    }

    func bookmarks(for platform: MediaPlatform) -> [BrowserBookmark] {
        sessionStore.snapshot.bookmarks.filter { $0.platform == platform }
    }

    func openBookmark(_ bookmark: BrowserBookmark) {
        if Self.multiTabPlatforms.contains(bookmark.platform) {
            _ = addTab(for: bookmark.platform, with: bookmark.url)
        } else if let webView = webView(for: bookmark.platform) {
            webView.load(URLRequest(url: bookmark.url))
        }
    }

    func updateLastSelectedPlatform(_ platform: MediaPlatform) {
        persistSessionSnapshot(lastSelectedPlatform: platform)
    }

    func recordNavigation(to url: URL, for platform: MediaPlatform, tabID: UUID) {
        mutateSessionTab(platform: platform, tabID: tabID) { tab in
            let nextIndex = tab.currentHistoryIndex + 1
            if nextIndex < tab.historyURLs.count {
                tab.historyURLs.removeSubrange(nextIndex...)
            }
            if tab.historyURLs.last != url {
                tab.historyURLs.append(url)
            }
            tab.currentURL = url
            tab.currentHistoryIndex = max(0, tab.historyURLs.count - 1)
        }
        syncRuntimeTab(platform: platform, tabID: tabID)
    }

    func stepHistory(_ direction: HistoryDirection, for platform: MediaPlatform, tabID: UUID) {
        mutateSessionTab(platform: platform, tabID: tabID) { tab in
            guard !tab.historyURLs.isEmpty else { return }
            switch direction {
            case .back:
                tab.currentHistoryIndex = max(0, tab.currentHistoryIndex - 1)
            case .forward:
                tab.currentHistoryIndex = min(tab.historyURLs.count - 1, tab.currentHistoryIndex + 1)
            }
            tab.currentURL = tab.historyURLs[tab.currentHistoryIndex]
        }
        syncRuntimeTab(platform: platform, tabID: tabID)
    }

    func sessionTab(for platform: MediaPlatform, tabID: UUID) -> PersistedBrowserTab? {
        sessionByPlatform[platform]?.tabs.first(where: { $0.id == tabID })
    }

    func registerWebView(_ wv: WKWebView, for platform: MediaPlatform) {
        webViews[platform] = wv
    }

    func registerMultiTabWebView(_ wv: WKWebView, for platform: MediaPlatform, tabID: UUID) {
        multiTabWebViews[platform, default: [:]][tabID] = wv
    }

    func load(_ url: URL, for platform: MediaPlatform, tabID: UUID) {
        syncNavigation(to: url, for: platform, tabID: tabID, source: .explicitLoad)

        guard let webView = multiTabWebView(for: platform, tabID: tabID) else {
            AppLogger.log("Browser navigate failed: no webView for \(platform.rawValue) tab \(tabID)")
            return
        }
        AppLogger.log("Browser navigate: \(platform.rawValue) tab \(tabID) -> \(url.absoluteString)")
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData)
        webView.stopLoading()
        webView.load(request)

        let escaped = url.absoluteString
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "'", with: "\\'")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            webView.evaluateJavaScript("window.location.href='\(escaped)'")
        }
    }

    func synchronizeCompletedNavigation(to url: URL, for platform: MediaPlatform, tabID: UUID) {
        syncNavigation(to: url, for: platform, tabID: tabID, source: .committed)
    }

    func finishPopupTab(_ tabID: UUID) {
        guard let opener = popupOpeners.removeValue(forKey: tabID) else { return }
        if let openerWebView = multiTabWebView(for: opener.platform, tabID: opener.openerTabID) {
            openerWebView.reload()
        }
        closeTab(tabID, platform: opener.platform)
        if sessionTab(for: opener.platform, tabID: opener.openerTabID) != nil {
            setActiveTab(opener.openerTabID, platform: opener.platform)
        }
    }

    func isPopupTab(_ tabID: UUID) -> Bool {
        popupOpeners[tabID] != nil
    }

    func pauseAllWebViews(except activePlatform: MediaPlatform? = nil, activeTab: UUID? = nil) {
        let pauseScript = "document.querySelectorAll('video,audio').forEach(function(e){e.pause()})"
        for (platform, view) in webViews where platform != activePlatform {
            (view as? WKWebView)?.evaluateJavaScript(pauseScript)
        }
        for (platform, tabs) in multiTabWebViews {
            for (tabID, webView) in tabs {
                if platform == activePlatform && tabID == activeTab { continue }
                webView.evaluateJavaScript(pauseScript)
            }
        }
    }

    private func appendSessionTab(_ tab: PersistedBrowserTab, platform: MediaPlatform, makeActive: Bool) {
        var session = sessionByPlatform[platform] ?? PersistedPlatformSession(platform: platform, tabs: [], activeTabID: nil)
        session.tabs.append(tab)
        if makeActive {
            session.activeTabID = tab.id
        }
        sessionByPlatform[platform] = session
        persistSessionSnapshot()
    }

    private func persistSessionSnapshot(
        bookmarks: [BrowserBookmark]? = nil,
        lastSelectedPlatform: MediaPlatform? = nil
    ) {
        let currentSnapshot = sessionStore.snapshot
        sessionStore.replaceSnapshot(
            BrowserSessionSnapshot(
                platformSessions: sessionByPlatform.values.sorted { $0.platform.rawValue < $1.platform.rawValue },
                bookmarks: bookmarks ?? currentSnapshot.bookmarks,
                lastSelectedPlatform: lastSelectedPlatform ?? currentSnapshot.lastSelectedPlatform
            )
        )
    }

    private func mutateRuntimeTab(platform: MediaPlatform, tabID: UUID, _ mutate: (inout PlatformTab) -> Void) {
        guard var tabs = tabGroups[platform],
              let index = tabs.firstIndex(where: { $0.id == tabID }) else { return }
        mutate(&tabs[index])
        tabGroups[platform] = tabs
    }

    private func mutateSessionTab(platform: MediaPlatform, tabID: UUID, _ mutate: (inout PersistedBrowserTab) -> Void) {
        guard var session = sessionByPlatform[platform],
              let index = session.tabs.firstIndex(where: { $0.id == tabID }) else { return }
        mutate(&session.tabs[index])
        sessionByPlatform[platform] = session
        persistSessionSnapshot()
    }

    private func reorderTabsForPinnedState(platform: MediaPlatform) {
        guard let tabs = tabGroups[platform] else { return }
        let reorderedTabs = tabs.filter(\.isPinned) + tabs.filter { !$0.isPinned }
        tabGroups[platform] = reorderedTabs
        reorderSessionTabs(toMatch: reorderedTabs, platform: platform)
    }

    private func reorderSessionTabs(toMatch runtimeTabs: [PlatformTab], platform: MediaPlatform) {
        guard var session = sessionByPlatform[platform] else { return }
        let tabsByID = Dictionary(uniqueKeysWithValues: session.tabs.map { ($0.id, $0) })
        session.tabs = runtimeTabs.compactMap { tabsByID[$0.id] }
        if let activeTabID = activeTabs[platform] {
            session.activeTabID = activeTabID
        }
        sessionByPlatform[platform] = session
        persistSessionSnapshot()
    }

    private func syncRuntimeTab(platform: MediaPlatform, tabID: UUID) {
        guard let sessionTab = sessionTab(for: platform, tabID: tabID) else { return }
        mutateRuntimeTab(platform: platform, tabID: tabID) { runtimeTab in
            runtimeTab.url = sessionTab.currentURL
            runtimeTab.title = sessionTab.title
            runtimeTab.isTitleManuallyEdited = sessionTab.isTitleManuallyEdited
            runtimeTab.isPinned = sessionTab.isPinned
        }
    }

    private func resetRuntimeState() {
        browserStates.values.forEach { $0.unbind() }
        multiTabBrowserStates.values.flatMap(\.values).forEach { $0.unbind() }
        browserStates.removeAll()
        multiTabBrowserStates.removeAll()
        webViews.removeAll()
        multiTabWebViews.removeAll()
        popupOpeners.removeAll()
        pendingNavigationURLs.removeAll()
        popupWebView = nil
        popupPlatform = nil
        popupShowing = false
        popupOriginHost = nil
        activeTabs.removeAll()
        tabGroups.removeAll()
        tabCounters.removeAll()
    }

    private enum NavigationSyncSource {
        case explicitLoad
        case committed
    }

    private func syncNavigation(to url: URL, for platform: MediaPlatform, tabID: UUID, source: NavigationSyncSource) {
        switch source {
        case .explicitLoad:
            recordNavigation(to: url, for: platform, tabID: tabID)
            pendingNavigationURLs[platform, default: [:]][tabID] = url
        case .committed:
            let pendingURL = pendingNavigationURLs[platform]?[tabID]
            if pendingURL == url {
                pendingNavigationURLs[platform]?[tabID] = nil
                syncRuntimeTab(platform: platform, tabID: tabID)
                return
            }

            if let tab = sessionTab(for: platform, tabID: tabID),
               let existingIndex = tab.historyURLs.firstIndex(of: url),
               abs(existingIndex - tab.currentHistoryIndex) == 1 {
                mutateSessionTab(platform: platform, tabID: tabID) { sessionTab in
                    sessionTab.currentHistoryIndex = existingIndex
                    sessionTab.currentURL = url
                }
            } else {
                recordNavigation(to: url, for: platform, tabID: tabID)
            }
        }
    }
}

// MARK: - Single-tab Persistent WebView Wrapper

struct PersistentSingleWebView: NSViewRepresentable {
    let url: URL
    let platform: MediaPlatform
    let isVisible: Bool
    @Environment(PersistentWebViewManager.self) private var manager

    func makeNSView(context: Context) -> WKWebView {
        if let existing = manager.webView(for: platform) {
            existing.navigationDelegate = context.coordinator
            existing.uiDelegate = context.coordinator
            manager.browserState(for: platform).bind(to: existing)
            return existing
        }

        let view = WKWebView(frame: .zero, configuration: makeBrowserConfiguration())
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator
        view.customUserAgent = desktopChromeUserAgent
        view.load(URLRequest(url: url))
        manager.registerWebView(view, for: platform)
        manager.browserState(for: platform).bind(to: view)
        return view
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {
        if !isVisible {
            nsView.evaluateJavaScript("document.querySelectorAll('video,audio').forEach(function(e){e.pause()})")
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(manager: manager, platform: platform) }

    class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
        let manager: PersistentWebViewManager
        let platform: MediaPlatform
        init(manager: PersistentWebViewManager, platform: MediaPlatform) {
            self.manager = manager
            self.platform = platform
        }
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let navURL = navigationAction.request.url else { decisionHandler(.cancel); return }
            let scheme = navURL.scheme?.lowercased() ?? ""
            if ["http", "https", "about", "data", "blob", "file"].contains(scheme) {
                decisionHandler(.allow); return
            }
            if scheme != "" && scheme != "javascript" {
                openExternalURLIfAvailable(navURL)
                decisionHandler(.cancel); return
            }
            decisionHandler(.allow)
        }
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            configuration.websiteDataStore = .default()
            let popup = WKWebView(frame: .zero, configuration: configuration)
            popup.navigationDelegate = self
            popup.uiDelegate = self
            popup.customUserAgent = webView.customUserAgent
            manager.popupWebView = popup
            manager.popupPlatform = platform
            manager.popupOriginHost = webView.url?.host
            manager.popupShowing = true
            return popup
        }

        // WKScriptMessageHandler for console capture
        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            if message.name == "console", let body = message.body as? String {
                print("[WebView JS] \(body)")
            }
        }

// Handle JavaScript alerts
        func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                     initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
            completionHandler()
        }
        func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                     initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
            completionHandler(true)
        }
        func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String,
                     defaultText: String?, initiatedByFrame frame: WKFrameInfo,
                     completionHandler: @escaping (String?) -> Void) {
            completionHandler(defaultText)
        }
    }
}

// MARK: - Multi-tab Persistent WebView Wrapper

struct PersistentMultiTabWebView: NSViewRepresentable {
    let url: URL
    let platform: MediaPlatform
    let tabID: UUID
    let isVisible: Bool
    @Environment(PersistentWebViewManager.self) private var manager

    func makeNSView(context: Context) -> WKWebView {
        if let existing = manager.multiTabWebView(for: platform, tabID: tabID) {
            existing.navigationDelegate = context.coordinator
            existing.uiDelegate = context.coordinator
            manager.browserState(for: platform, tabID: tabID).bind(to: existing)
            return existing
        }

        let view = WKWebView(frame: .zero, configuration: makeBrowserConfiguration())
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator
        view.customUserAgent = desktopChromeUserAgent
        view.load(URLRequest(url: url))
        manager.registerMultiTabWebView(view, for: platform, tabID: tabID)
        manager.browserState(for: platform, tabID: tabID).bind(to: view)
        return view
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {
        if !isVisible {
            nsView.evaluateJavaScript("document.querySelectorAll('video,audio').forEach(function(e){e.pause()})")
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(manager: manager, platform: platform, tabID: tabID) }

    class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
        let manager: PersistentWebViewManager
        let platform: MediaPlatform
        let tabID: UUID
        init(manager: PersistentWebViewManager, platform: MediaPlatform, tabID: UUID) {
            self.manager = manager
            self.platform = platform
            self.tabID = tabID
        }
        // WKScriptMessageHandler — capture JS console for debugging
        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            if message.name == "console", let body = message.body as? String {
                print("[WebView JS] \(body)")
            }
        }
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let navURL = navigationAction.request.url else { decisionHandler(.cancel); return }
            let scheme = navURL.scheme?.lowercased() ?? ""
            if webSchemes.contains(scheme) {
                if navigationAction.targetFrame == nil {
                    decisionHandler(.cancel)
                    manager.addTab(for: platform, with: navURL)
                    return
                }
                decisionHandler(.allow); return
            }
            if scheme != "" && scheme != "javascript" {
                openExternalURLIfAvailable(navURL)
                decisionHandler(.cancel); return
            }
            decisionHandler(.allow)
        }
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            configuration.websiteDataStore = .default()
            let popup = WKWebView(frame: .zero, configuration: configuration)
            popup.navigationDelegate = self
            popup.uiDelegate = self
            popup.customUserAgent = webView.customUserAgent
            let popupURL = navigationAction.request.url ?? URL(string: "about:blank")!
            let openerTabID = shouldRefreshOpenerAfterPopup(url: popupURL, platform: platform) ? tabID : nil
            manager.addTab(for: platform, with: popupURL, webView: popup, openerTabID: openerTabID)
            return popup
        }

        func webViewDidClose(_ webView: WKWebView) {
            manager.finishPopupTab(tabID)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            if let url = webView.url {
                manager.synchronizeCompletedNavigation(to: url, for: platform, tabID: tabID)
            }
            guard manager.isPopupTab(tabID),
                  let host = webView.url?.host?.lowercased(),
                  host.hasSuffix("zhihu.com") else { return }
            manager.finishPopupTab(tabID)
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            AppLogger.log("Browser provisional navigation failed: \(webView.url?.absoluteString ?? "nil") error=\(error.localizedDescription)")
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            AppLogger.log("Browser navigation failed: \(webView.url?.absoluteString ?? "nil") error=\(error.localizedDescription)")
        }
        // Handle JavaScript alerts
        func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                     initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
            completionHandler()
        }
        func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                     initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
            completionHandler(true)
        }
        func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String,
                     defaultText: String?, initiatedByFrame frame: WKFrameInfo,
                     completionHandler: @escaping (String?) -> Void) {
            completionHandler(defaultText)
        }
    }
}


// MARK: - Popup WebView Wrapper

struct PopupWebViewWrapper: NSViewRepresentable {
    let webView: WKWebView
    let manager: PersistentWebViewManager

    func makeNSView(context: Context) -> WKWebView {
        return webView
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {
        // Auto-close when popup navigates back to original domain
        if let currentHost = nsView.url?.host,
           let originHost = manager.popupOriginHost,
           currentHost == originHost {
            DispatchQueue.main.async {
                manager.popupShowing = false
                manager.popupWebView = nil
            }
        }
    }
}
