import SwiftUI
import UniformTypeIdentifiers
import WebKit

struct MediaView: View {
    @Environment(PlayerViewModel.self) private var playerViewModel
    @AppStorage("lastMediaPlatform") private var platformName: String = MediaPlatform.iptv.rawValue
    @AppStorage("platformOrder") private var platformOrderData: Data = Data()
    @State private var selectedPlatform: MediaPlatform = .iptv
    @State private var platformOrder: [MediaPlatform] = MediaPlatform.draggableCases
    @State private var iptvChannels: [M3UChannel] = []
    @State private var selectedSource: String = M3UParser.builtInSources[0].name
    @State private var isLoading = false
    @State private var groupedChannels: [(String, [M3UChannel])] = []
    @State private var selectedGroup: String?
    @State private var searchText = ""
    @State private var renamingTabID: UUID?
    @State private var renameText: String = ""
    @State private var addressBarTexts: [UUID: String] = [:]
    @State private var singleTabAddressBarTexts: [MediaPlatform: String] = [:]
    @State private var isPlatformBarVisible = true
    @State private var draggingTabID: UUID?

    var body: some View {
        VStack(spacing: 0) {
            if isPlatformBarVisible {
                HStack(spacing: 0) {
                    ScrollViewReader { proxy in
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(Array(platformOrder.enumerated()), id: \.element) { idx, p in
                                    Text(p.name)
                                        .font(.caption)
                                        .padding(.horizontal, 10).padding(.vertical, 5)
                                        .background(selectedPlatform == p ? Color.accentColor : Color.secondary.opacity(0.2))
                                        .clipShape(RoundedRectangle(cornerRadius: 7))
                                        .contentShape(Rectangle())
                                        .onTapGesture { selectedPlatform = p }
                                        .contextMenu {
                                            if idx > 0 {
                                                Button { withAnimation { platformOrder.swapAt(idx, idx-1); saveOrder() } } label: {
                                                    Label("左移", systemImage: "arrow.left")
                                                }
                                            }
                                            if idx < platformOrder.count - 1 {
                                                Button { withAnimation { platformOrder.swapAt(idx, idx+1); saveOrder() } } label: {
                                                    Label("右移", systemImage: "arrow.right")
                                                }
                                            }
                                            Divider()
                                            Button { withAnimation { platformOrder = MediaPlatform.draggableCases; saveOrder() } } label: {
                                                Label("恢复默认顺序", systemImage: "arrow.counterclockwise")
                                            }
                                        }
                                }
                            }
                            .padding(.leading, 12).padding(.vertical, 6)
                        }
                    }

                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            isPlatformBarVisible = false
                        }
                    } label: {
                        Image(systemName: "chevron.up")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 8)
                    .help("收起标签栏")
                }

                Divider()
            } else {
                // Restore strip
                HStack {
                    Spacer()
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            isPlatformBarVisible = true
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "chevron.down")
                                .font(.caption2)
                            Text(selectedPlatform.name)
                                .font(.caption2)
                        }
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                    }
                    .buttonStyle(.plain)
                    .help("展开标签栏")
                    Spacer()
                }
                .background(Color.primary.opacity(0.04))

                Divider()
            }

            if selectedPlatform == .iptv {
                iptvContent
            } else if PersistentWebViewManager.persistentPlatforms.contains(selectedPlatform) {
                ZStack {
                    persistentWebViewContent
                    // Popup overlay for OAuth / login dialogs
                    if webViewManager.popupShowing, let popup = webViewManager.popupWebView {
                        popupOverlayView(webView: popup)
                    }
                }
            } else {
                PlatformWebView(url: selectedPlatform.url)
                    .id(selectedPlatform.rawValue)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            restoreOrder()
            if !platformName.isEmpty, let plat = MediaPlatform(rawValue: platformName) {
                selectedPlatform = plat
            }
            webViewManager.updateLastSelectedPlatform(selectedPlatform)
            pauseHiddenWebViews(activePlatform: selectedPlatform)
        }
        .onDisappear {
            webViewManager.pauseAllWebViews()
        }
        .onChange(of: selectedPlatform) { _, p in
            platformName = p.rawValue
            webViewManager.updateLastSelectedPlatform(p)
            pauseHiddenWebViews(activePlatform: p)
        }
        .task { await loadDefaultSource() }
    }


    // MARK: - Persistent WebView

    @Environment(PersistentWebViewManager.self) private var webViewManager

    @ViewBuilder
    private var persistentWebViewContent: some View {
        let p = selectedPlatform
        Group {
            if PersistentWebViewManager.multiTabPlatforms.contains(p) {
                VStack(spacing: 0) {
                    persistentTabBar(for: p)
                    if let tabs = webViewManager.tabGroups[p],
                       let active = webViewManager.activeTabs[p],
                       let tab = tabs.first(where: { $0.id == active }) {
                        VStack(spacing: 0) {
                            browserToolbar(for: p, tabID: tab.id)
                            PersistentMultiTabWebView(url: tab.url, platform: p, tabID: tab.id, isVisible: true)
                        }
                        .id(tab.id)
                    } else {
                        Color.clear
                    }
                }
            } else if let url = PersistentWebViewManager.defaultURLs[p] {
                VStack(spacing: 0) {
                    singleTabBrowserToolbar(for: p)
                    PersistentSingleWebView(url: url, platform: p, isVisible: true)
                }
            }
        }
        .onAppear {
            if PersistentWebViewManager.multiTabPlatforms.contains(selectedPlatform) {
                webViewManager.ensureTabs(for: selectedPlatform)
            }
        }
        .onChange(of: selectedPlatform) { _, newP in
            if PersistentWebViewManager.multiTabPlatforms.contains(newP) {
                webViewManager.ensureTabs(for: newP)
            }
            pauseHiddenWebViews(activePlatform: newP)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func pauseHiddenWebViews(activePlatform: MediaPlatform) {
        webViewManager.pauseAllWebViews(
            except: activePlatform,
            activeTab: webViewManager.activeTabs[activePlatform]
        )
    }

    @ViewBuilder
    private func browserToolbar(for platform: MediaPlatform, tabID: UUID) -> some View {
        let state = webViewManager.browserState(for: platform, tabID: tabID)
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Button {
                    state.goBack()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .disabled(!state.canGoBack)
                .opacity(state.canGoBack ? 1 : 0.3)

                Button {
                    state.goForward()
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .disabled(!state.canGoForward)
                .opacity(state.canGoForward ? 1 : 0.3)

                Button {
                    if state.isLoading {
                        state.stopLoading()
                    } else {
                        state.reload()
                    }
                } label: {
                    Image(systemName: state.isLoading ? "xmark" : "arrow.clockwise")
                        .font(.caption)
                }
                .buttonStyle(.plain)

                // Home button — go to platform default URL
                Button {
                    if let defaultURL = PersistentWebViewManager.defaultURLs[platform] {
                        state.load(url: defaultURL)
                        addressBarTexts[tabID] = defaultURL.absoluteString
                    }
                } label: {
                    Image(systemName: "house")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .help("返回首页")

                Button {
                    if let activeTabID = webViewManager.activeTabs[platform] {
                        webViewManager.toggleBookmark(for: platform, tabID: activeTabID)
                    }
                } label: {
                    Image(systemName: webViewManager.isBookmarked(platform: platform, tabID: tabID) ? "star.fill" : "star")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .help("收藏当前网页")

                Menu {
                    Button(webViewManager.isBookmarked(platform: platform, tabID: tabID) ? "取消收藏当前页" : "收藏当前页") {
                        webViewManager.toggleBookmark(for: platform, tabID: tabID)
                    }
                    Divider()
                    ForEach(webViewManager.bookmarks(for: platform)) { bookmark in
                        Button(bookmark.title) {
                            webViewManager.openBookmark(bookmark)
                        }
                    }
                } label: {
                    Image(systemName: "chevron.down.circle")
                        .font(.caption)
                }
                .menuStyle(.borderlessButton)

                TextField(
                    "输入网址或搜索...",
                    text: Binding(
                        get: { urlBarText(for: platform, tabID: tabID, state: state) },
                        set: { newValue in
                            addressBarTexts[tabID] = newValue
                        }
                    )
                )
                .textFieldStyle(.plain)
                .font(.caption)
                .onSubmit { navigateActiveAddressBar(platform: platform) }

                Button {
                    navigateActiveAddressBar(platform: platform)
                } label: {
                    Image(systemName: "arrow.right.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("前往")

                if !(addressBarTexts[tabID] ?? "").isEmpty {
                    Button {
                        addressBarTexts[tabID] = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background(Color.primary.opacity(0.06))

            // Progress bar
            if state.isLoading {
                GeometryReader { geo in
                    Rectangle()
                        .fill(Color.accentColor)
                        .frame(width: geo.size.width * state.estimatedProgress, height: 2)
                        .animation(.linear(duration: 0.1), value: state.estimatedProgress)
                }
                .frame(height: 2)
            }
        }
    }

    private func urlBarText(for platform: MediaPlatform, tabID: UUID, state: BrowserState) -> String {
        if let existing = addressBarTexts[tabID], !existing.isEmpty {
            return existing
        }
        return state.currentURL?.absoluteString ?? ""
    }

    
    @ViewBuilder
    private func singleTabBrowserToolbar(for platform: MediaPlatform) -> some View {
        let state = webViewManager.browserState(for: platform)
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Button {
                    state.goBack()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .disabled(!state.canGoBack)
                .opacity(state.canGoBack ? 1 : 0.3)

                Button {
                    state.goForward()
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .disabled(!state.canGoForward)
                .opacity(state.canGoForward ? 1 : 0.3)

                Button {
                    if state.isLoading {
                        state.stopLoading()
                    } else {
                        state.reload()
                    }
                } label: {
                    Image(systemName: state.isLoading ? "xmark" : "arrow.clockwise")
                        .font(.caption)
                }
                .buttonStyle(.plain)

                // Home button — go to platform default URL
                Button {
                    if let defaultURL = PersistentWebViewManager.defaultURLs[platform] {
                        state.load(url: defaultURL)
                        singleTabAddressBarTexts[platform] = defaultURL.absoluteString
                    }
                } label: {
                    Image(systemName: "house")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .help("返回首页")

                // Open in Safari
                Button {
                    if let url = state.currentURL {
                        NSWorkspace.shared.open(url)
                    }
                } label: {
                    Image(systemName: "safari")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .help("在 Safari 中打开")

                TextField(
                    "输入网址或搜索...",
                    text: Binding(
                        get: { singleTabAddressBarText(for: platform, state: state) },
                        set: { newValue in
                            singleTabAddressBarTexts[platform] = newValue
                        }
                    )
                )
                .textFieldStyle(.plain)
                .font(.caption)
                .onSubmit { navigateSingleTabAddressBar(platform: platform) }

                Button {
                    navigateSingleTabAddressBar(platform: platform)
                } label: {
                    Image(systemName: "arrow.right.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("前往")

                if !(singleTabAddressBarTexts[platform] ?? "").isEmpty {
                    Button {
                        singleTabAddressBarTexts[platform] = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background(Color.primary.opacity(0.06))

            if state.isLoading {
                GeometryReader { geo in
                    Rectangle()
                        .fill(Color.accentColor)
                        .frame(width: geo.size.width * state.estimatedProgress, height: 2)
                        .animation(.linear(duration: 0.1), value: state.estimatedProgress)
                }
                .frame(height: 2)
            }
        }
    }

    private func singleTabAddressBarText(for platform: MediaPlatform, state: BrowserState) -> String {
        if let existing = singleTabAddressBarTexts[platform], !existing.isEmpty {
            return existing
        }
        return state.currentURL?.absoluteString ?? ""
    }

    

    @ViewBuilder
    private func popupOverlayView(webView popup: WKWebView) -> some View {
        VStack(spacing: 0) {
            // Toolbar
            HStack(spacing: 8) {
                Text(popup.url?.absoluteString ?? "弹窗")
                    .font(.caption)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    webViewManager.popupShowing = false
                    webViewManager.popupWebView = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("关闭弹窗")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.regularMaterial)

            Divider()

            // Popup WebView
            PopupWebViewWrapper(webView: popup, manager: webViewManager)
        }
        .frame(width: 500, height: 550)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .shadow(radius: 20)
        .padding(40)
    }

    private func navigateActiveAddressBar(platform: MediaPlatform) {
        guard let activeTabID = webViewManager.activeTabs[platform] else { return }
        if addressBarTexts[activeTabID] == nil {
            addressBarTexts[activeTabID] = webViewManager.browserState(for: platform, tabID: activeTabID).currentURL?.absoluteString
        }
        navigateAddressBar(platform: platform, tabID: activeTabID)
    }

    private func navigateAddressBar(platform: MediaPlatform, tabID: UUID) {
        guard let text = addressBarTexts[tabID], !text.isEmpty else { return }
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        var urlString = trimmed
        if !urlString.contains("://") {
            if urlString.contains(".") && !urlString.contains(" ") {
                urlString = "https://" + urlString
            } else {
                // Search query: use platform default search
                let encoded = urlString.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? urlString
                let base: String
                switch platform {
                case .google: base = "https://www.google.com/search?q="
                case .bing: base = "https://www.bing.com/search?q="
                default: base = "https://www.google.com/search?q="
                }
                urlString = base + encoded
            }
        }
        guard let url = URL(string: urlString) else { return }
        webViewManager.load(url, for: platform, tabID: tabID)
        // Update address bar to show the actual URL
        addressBarTexts[tabID] = urlString
    }

    private func navigateSingleTabAddressBar(platform: MediaPlatform) {
        guard let text = singleTabAddressBarTexts[platform], !text.isEmpty else { return }
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        var urlString = trimmed
        if !urlString.contains("://") {
            if urlString.contains(".") && !urlString.contains(" ") {
                urlString = "https://" + urlString
            } else {
                // Search query: use platform default search
                let encoded = urlString.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? urlString
                let base: String
                switch platform {
                case .google: base = "https://www.google.com/search?q="
                case .bing: base = "https://www.bing.com/search?q="
                default: base = "https://www.google.com/search?q="
                }
                urlString = base + encoded
            }
        }
        guard let url = URL(string: urlString) else { return }
        if let webView = webViewManager.webView(for: platform) {
            webView.load(URLRequest(url: url))
        }
        // Update address bar to show the actual URL
        singleTabAddressBarTexts[platform] = urlString
    }

    private func persistentTabBar(for platform: MediaPlatform) -> some View {
        let tabs = webViewManager.tabGroups[platform] ?? []
        let active = webViewManager.activeTabs[platform]
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(tabs) { tab in
                    HStack(spacing: 4) {
                        if renamingTabID == tab.id {
                            TextField("", text: $renameText)
                                .textFieldStyle(.plain)
                                .font(.caption)
                                .frame(width: 100)
                                .onSubmit {
                                    webViewManager.renameTab(tab.id, platform: platform, to: renameText.trimmingCharacters(in: .whitespaces))
                                    renamingTabID = nil
                                }
                                .onExitCommand {
                                    renamingTabID = nil
                                }
                        } else {
                            Text(tab.title.isEmpty ? "新标签页" : tab.title)
                                .font(.caption).fontWeight(tab.id == active ? .semibold : .regular)
                                .lineLimit(1).frame(maxWidth: 120)
                        }
                        if tabs.count > 1 {
                            Button(action: { webViewManager.closeTab(tab.id, platform: platform) }) {
                                Image(systemName: "xmark")
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundStyle(.secondary)
                            }.buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(tab.id == active ? Color.accentColor : Color.secondary.opacity(0.2))
                    .clipShape(RoundedRectangle(cornerRadius: 7))
                    .contentShape(Rectangle())
                    .onTapGesture { webViewManager.setActiveTab(tab.id, platform: platform) }
                    .onDrag {
                        draggingTabID = tab.id
                        return NSItemProvider(object: tab.id.uuidString as NSString)
                    }
                    .onDrop(of: [.text], isTargeted: nil) { _ in
                        guard let draggingTabID else { return false }
                        webViewManager.moveTab(draggingTabID, before: tab.id, platform: platform)
                        self.draggingTabID = nil
                        return true
                    }
                    .contextMenu {
                        Button {
                            renamingTabID = tab.id
                            renameText = tab.title
                        } label: {
                            Label("重命名", systemImage: "pencil")
                        }
                        Button {
                            webViewManager.duplicateTab(tab.id, platform: platform)
                        } label: {
                            Label("复制标签页", systemImage: "plus.square.on.square")
                        }
                        Button {
                            if tab.isPinned {
                                webViewManager.unpinTab(tab.id, platform: platform)
                            } else {
                                webViewManager.pinTab(tab.id, platform: platform)
                            }
                        } label: {
                            Label(tab.isPinned ? "取消固定标签页" : "固定标签页", systemImage: "pin")
                        }
                    }
                }
                Button(action: { webViewManager.addTab(for: platform) }) {
                    Image(systemName: "plus").font(.body).fontWeight(.medium)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(Color.secondary.opacity(0.15))
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                }.buttonStyle(.plain)
            }
            .padding(.horizontal, 8).padding(.vertical, 6)
        }
    }

    // MARK: - IPTV

    @ViewBuilder private var iptvContent: some View {
        if isLoading {
            VStack { Spacer(); ProgressView("加载直播源..."); Spacer() }
        } else if iptvChannels.isEmpty {
            VStack {
                Spacer()
                ContentUnavailableView("暂无直播频道", systemImage: "tv.slash", description: Text("选择一个直播源"))
                Spacer()
            }
        } else {
            HSplitView {
                channelListView.frame(minWidth: 180, idealWidth: 220).background(.regularMaterial)
                VStack {
                    if playerViewModel.isPresentingPlayer, let item = playerViewModel.currentItem {
                        HStack {
                            Image(systemName: "play.tv").foregroundStyle(.orange)
                            Text(item.name).font(.headline).lineLimit(1)
                            Spacer(); Text("直播中").font(.caption).foregroundStyle(.green)
                        }.padding(.horizontal, 12).padding(.vertical, 6).background(.regularMaterial)
                    }
                    Spacer()
                    ContentUnavailableView(playerViewModel.isPresentingPlayer ? "正在播放" : "选择频道",
                        systemImage: playerViewModel.isPresentingPlayer ? "play.rectangle.fill" : "tv",
                        description: Text(playerViewModel.isPresentingPlayer ? "在首页播放器中观看" : "从左侧选择频道"))
                    Spacer()
                }
            }
        }
    }

    @ViewBuilder private var channelListView: some View {
        VStack(spacing: 0) {
            Picker("源", selection: $selectedSource) {
                ForEach(M3UParser.builtInSources, id: \.name) { Text($0.name).tag($0.name) }
            }.pickerStyle(.menu).padding(.horizontal, 8).padding(.vertical, 6)
            .onChange(of: selectedSource) { _, s in Task { await loadSource(named: s) } }
            Divider()
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary).font(.caption)
                TextField("搜索", text: $searchText).textFieldStyle(.plain).font(.caption)
                if !searchText.isEmpty {
                    Button { searchText = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }.buttonStyle(.plain)
                }
            }.padding(.horizontal, 8).padding(.vertical, 4)
            Divider()
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    Button("全部") { selectedGroup = nil }
                        .font(.caption).padding(.horizontal, 8).padding(.vertical, 3)
                        .background(selectedGroup == nil ? Color.accentColor : Color.secondary.opacity(0.2))
                        .clipShape(Capsule()).buttonStyle(.plain)
                    ForEach(groupedChannels.map(\.0), id: \.self) { g in
                        Button(g) { selectedGroup = g }
                            .font(.caption).padding(.horizontal, 8).padding(.vertical, 3)
                            .background(selectedGroup == g ? Color.accentColor : Color.secondary.opacity(0.2))
                            .clipShape(Capsule()).buttonStyle(.plain)
                    }
                }.padding(.horizontal, 8).padding(.vertical, 4)
            }
            Divider()
            List(filteredChannels, id: \.id) { ch in
                Button { playChannel(ch) } label: {
                    HStack {
                        Circle().fill(playerViewModel.currentItem?.name == ch.name ? .orange : .secondary.opacity(0.3))
                            .frame(width: 6, height: 6)
                        Text(ch.name).font(.caption).lineLimit(1)
                    }
                }.buttonStyle(.plain)
            }.listStyle(.plain).scrollContentBackground(.hidden)
        }
    }

    private var filteredChannels: [M3UChannel] {
        let base = selectedGroup.flatMap { g in iptvChannels.filter { $0.groupTitle == g } } ?? iptvChannels
        return searchText.isEmpty ? base : base.filter { $0.name.localizedCaseInsensitiveContains(searchText) }
    }

    private func playChannel(_ ch: M3UChannel) {
        let ep = Episode(name: ch.name, url: ch.url)
        let src = PlaySource(name: "IPTV", sourceKey: "iptv-\(selectedSource)", episodes: [ep])
        let item = MediaItem(id: ch.name, name: ch.name, cover: ch.tvgLogo ?? "",
                             year: nil, area: nil, type: "直播", sourceKey: src.sourceKey ?? "", remarks: nil)
        playerViewModel.play(item: item, source: src, episode: ep, url: ch.url)
    }

    private func loadBundledData() {
        let chs = M3UParser.loadBundled()
        iptvChannels = chs; groupedChannels = groupChannels(chs)
    }
    private func loadSource(named name: String) async {
        if name.hasPrefix("📦") { isLoading = true; loadBundledData(); isLoading = false; return }
        guard let s = M3UParser.builtInSources.first(where: { $0.name == name }),
              let u = URL(string: s.url) else { return }
        isLoading = true
        do {
            let chs = try await M3UParser.fetch(from: u)
            await MainActor.run { iptvChannels = chs; groupedChannels = groupChannels(chs); isLoading = false }
        } catch {
            AppLogger.log("IPTV fail: \(error)"); await MainActor.run { isLoading = false }
        }
    }
    private func loadDefaultSource() async {
        selectedSource.hasPrefix("📦") ? loadBundledData() : await loadSource(named: selectedSource)
    }
    private func groupChannels(_ chs: [M3UChannel]) -> [(String, [M3UChannel])] {
        let g = Dictionary(grouping: chs) { $0.groupTitle ?? "其他" }
        return g.keys.sorted { a, b in
            if a.hasPrefix("CCTV") && !b.hasPrefix("CCTV") { return true }
            if !a.hasPrefix("CCTV") && b.hasPrefix("CCTV") { return false }
            if a.contains("卫视") && !b.contains("卫视") { return true }
            if !a.contains("卫视") && b.contains("卫视") { return false }
            return a < b
        }.map { ($0, g[$0] ?? []) }
    }

    // MARK: - Order persistence

    private func restoreOrder() {
        if let saved = try? JSONDecoder().decode([String].self, from: platformOrderData),
           !saved.isEmpty {
            let restored = saved.compactMap { MediaPlatform(rawValue: $0) }
            if restored.count == MediaPlatform.draggableCases.count {
                platformOrder = restored
            }
        }
    }

    private func saveOrder() {
        let order = platformOrder.map { $0.rawValue }
        if let data = try? JSONEncoder().encode(order) {
            platformOrderData = data
        }
    }
}

// MARK: - WebView ZStack (persistent: Douyin/GitHub/Zhihu, others destroyed)

struct WebViewZStack: View {
    let selected: MediaPlatform

    static let persistentPlatforms: Set<MediaPlatform> = [.douyin, .github, .zhihu, .bilibili, .google, .bing]

    var body: some View {
        EmptyView()
    }
}


// MARK: - Douyin WebView (persistent + pause on hide)

struct DouyinWebView: NSViewRepresentable {
    let url: URL
    let isVisible: Bool

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsAirPlayForMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        let prefs = WKWebpagePreferences()
        prefs.allowsContentJavaScript = true
        config.defaultWebpagePreferences = prefs

        // CSS injection to fix cursor / data-detector issues on macOS (MutationObserver for SPA)
        let cssJS = """
        (function(){
          var css="*{cursor:auto!important}input,textarea,[contenteditable]{cursor:text!important}a,a *,button,[role=button],summary,select,label[for],input[type=submit],input[type=button],input[type=reset],input[type=file],details,.btn,[onclick]{cursor:pointer!important}";
          var style=document.createElement('style');
          style.id='mediacenter-cursor-fix';
          style.textContent=css;
          document.head.appendChild(style);
          new MutationObserver(function(){
            if(!document.getElementById('mediacenter-cursor-fix'))document.head.appendChild(style.cloneNode(true))
          }).observe(document.documentElement||document.body,{childList:true,subtree:true});
        })();
        """
        let script = WKUserScript(source: cssJS, injectionTime: .atDocumentEnd, forMainFrameOnly: false)
        config.userContentController.addUserScript(script)

        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator
        view.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
        view.load(URLRequest(url: url))
        return view
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {
        // Pause media when hidden
        if !isVisible {
            nsView.evaluateJavaScript("document.querySelectorAll('video,audio').forEach(function(e){e.pause()})")
        }
    }

    class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let navURL = navigationAction.request.url else { decisionHandler(.cancel); return }
            if ["http","https","about","data"].contains(navURL.scheme?.lowercased() ?? "") {
                if navigationAction.navigationType == .linkActivated {
                    decisionHandler(.cancel); webView.load(URLRequest(url: navURL)); return
                }
                decisionHandler(.allow); return
            }
            decisionHandler(.cancel)
        }
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let u = navigationAction.request.url { webView.load(URLRequest(url: u)) }; return nil
        }
    }
}

// MARK: - Platform WebView (destroyed on switch)

struct PlatformWebView: NSViewRepresentable {
    let url: URL

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsAirPlayForMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        let prefs = WKWebpagePreferences()
        prefs.allowsContentJavaScript = true
        config.defaultWebpagePreferences = prefs

        // CSS injection to fix cursor / data-detector issues on macOS (MutationObserver for SPA)
        let cssJS = """
        (function(){
          var css="*{cursor:auto!important}input,textarea,[contenteditable]{cursor:text!important}a,a *,button,[role=button],summary,select,label[for],input[type=submit],input[type=button],input[type=reset],input[type=file],details,.btn,[onclick]{cursor:pointer!important}";
          var style=document.createElement('style');
          style.id='mediacenter-cursor-fix';
          style.textContent=css;
          document.head.appendChild(style);
          new MutationObserver(function(){
            if(!document.getElementById('mediacenter-cursor-fix'))document.head.appendChild(style.cloneNode(true))
          }).observe(document.documentElement||document.body,{childList:true,subtree:true});
        })();
        """
        let script = WKUserScript(source: cssJS, injectionTime: .atDocumentEnd, forMainFrameOnly: false)
        config.userContentController.addUserScript(script)

        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator
        view.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
        view.load(URLRequest(url: url))
        return view
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {
        if nsView.url != url { nsView.load(URLRequest(url: url)) }
    }

    class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let navURL = navigationAction.request.url else { decisionHandler(.cancel); return }
            if ["http","https","about","data"].contains(navURL.scheme?.lowercased() ?? "") {
                if navigationAction.navigationType == .linkActivated {
                    decisionHandler(.cancel); webView.load(URLRequest(url: navURL)); return
                }
                decisionHandler(.allow); return
            }
            decisionHandler(.cancel)
        }
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let u = navigationAction.request.url { webView.load(URLRequest(url: u)) }; return nil
        }
    }
}

// MARK: - Legacy WebView (used by IPTV etc.)

struct WebView: NSViewRepresentable {
    let url: URL

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsAirPlayForMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        let prefs = WKWebpagePreferences()
        prefs.allowsContentJavaScript = true
        config.defaultWebpagePreferences = prefs

        // CSS injection to fix cursor / data-detector issues on macOS (MutationObserver for SPA)
        let cssJS = """
        (function(){
          var css="*{cursor:auto!important}input,textarea,[contenteditable]{cursor:text!important}a,a *,button,[role=button],summary,select,label[for],input[type=submit],input[type=button],input[type=reset],input[type=file],details,.btn,[onclick]{cursor:pointer!important}";
          var style=document.createElement('style');
          style.id='mediacenter-cursor-fix';
          style.textContent=css;
          document.head.appendChild(style);
          new MutationObserver(function(){
            if(!document.getElementById('mediacenter-cursor-fix'))document.head.appendChild(style.cloneNode(true))
          }).observe(document.documentElement||document.body,{childList:true,subtree:true});
        })();
        """
        let script = WKUserScript(source: cssJS, injectionTime: .atDocumentEnd, forMainFrameOnly: false)
        config.userContentController.addUserScript(script)

        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator
        view.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
        view.load(URLRequest(url: url))
        return view
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {
        if nsView.url != url { nsView.load(URLRequest(url: url)) }
    }

    class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let navURL = navigationAction.request.url else { decisionHandler(.cancel); return }
            let scheme = navURL.scheme?.lowercased() ?? ""
            if ["http", "https", "about", "data", "blob", "file"].contains(scheme) {
                if navigationAction.navigationType == .linkActivated {
                    decisionHandler(.cancel); webView.load(URLRequest(url: navURL)); return
                }
                decisionHandler(.allow); return
            }
            if scheme != "" && scheme != "javascript" {
                NSWorkspace.shared.open(navURL)
            }
            decisionHandler(.cancel)
        }
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let u = navigationAction.request.url { webView.load(URLRequest(url: u)) }; return nil
        }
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

// MARK: - Platforms

enum MediaPlatform: String, CaseIterable {
    case iptv, douyin, huya, douyu, bilibili, wb, github, zhihu, google, bing

    static let draggableCases: [MediaPlatform] = [.iptv, .douyin, .bilibili, .wb, .github, .zhihu, .google, .bing]
    var name: String {
        switch self {
        case .iptv: "直播"; case .douyin: "抖音"; case .huya: "虎牙"
        case .douyu: "斗鱼"; case .bilibili: "B站"; case .wb: "微博"
        case .github: "GitHub"; case .zhihu: "知乎"; case .google: "Google"; case .bing: "Bing"
        }
    }
    var icon: String {
        switch self {
        case .iptv: "tv"; case .douyin: "music.note"; case .huya: "gamecontroller"
        case .douyu: "fish"; case .bilibili: "play.rectangle"; case .wb: "bubble.right"
        case .github: "chevron.left.forwardslash.chevron.right"; case .zhihu: "text.rectangle.page"; case .google: "magnifyingglass"; case .bing: "globe"
        }
    }
    var url: URL {
        switch self {
        case .iptv: URL(string: "about:blank")!
        case .douyin: URL(string: "https://www.douyin.com")!
        case .huya: URL(string: "https://www.huya.com")!
        case .douyu: URL(string: "https://www.douyu.com")!
        case .bilibili: URL(string: "https://www.bilibili.com")!
        case .wb: URL(string: "https://m.weibo.cn")!
        case .github: URL(string: "https://github.com")!
        case .zhihu: URL(string: "https://www.zhihu.com")!
        case .bing: URL(string: "https://www.bing.com")!
        case .google: URL(string: "https://www.google.com")!
    }
}
}

// MARK: - Drag & Drop Delegate

struct PlatformDropDelegate: DropDelegate {
    let item: MediaPlatform
    @Binding var items: [MediaPlatform]
    let onReorder: () -> Void

    func performDrop(info: DropInfo) -> Bool {
        guard let fromIdx = items.firstIndex(of: item),
              let provider = info.itemProviders(for: [.text]).first else { return false }

        provider.loadItem(forTypeIdentifier: "public.text", options: nil) { (data, _) in
            guard let data = data as? Data,
                  let raw = String(data: data, encoding: .utf8),
                  let from = MediaPlatform(rawValue: raw),
                  let toIdx = items.firstIndex(where: { $0 == from }) else { return }

            DispatchQueue.main.async {
                withAnimation {
                    let moved = items.remove(at: toIdx)
                    let insertIdx = toIdx > fromIdx ? fromIdx : fromIdx
                    items.insert(moved, at: insertIdx)
                    onReorder()
                }
            }
        }
        return true
    }

    func dropUpdated(info: DropInfo) -> DropProposal {
        DropProposal(operation: .move)
    }
}
