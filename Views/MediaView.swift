import SwiftUI
import WebKit

// MARK: - Media Tab View

struct MediaView: View {
    @Environment(PlayerViewModel.self) private var playerViewModel
    @AppStorage("lastMediaPlatform") private var platformName: String = MediaPlatform.iptv.rawValue
    @State private var selectedPlatform: MediaPlatform = .iptv
    @State private var iptvChannels: [M3UChannel] = []
    @State private var selectedSource: String = M3UParser.builtInSources[0].name
    @State private var isLoading = false
    @State private var groupedChannels: [(String, [M3UChannel])] = []
    @State private var selectedGroup: String?
    @State private var searchText = ""

    var body: some View {
        VStack(spacing: 0) {
            Picker("平台", selection: $selectedPlatform) {
                ForEach(MediaPlatform.allCases, id: \.self) { platform in
                    Label(platform.name, systemImage: platform.icon).tag(platform)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 12).padding(.vertical, 8)

            Divider()

            if selectedPlatform == .iptv {
                iptvContent
            } else if MediaPlatform.nativePlatforms.contains(selectedPlatform) {
                nativeLiveView
            } else {
                WebViewZStack(selected: selectedPlatform)
            }
        }
        .onAppear {
            if !platformName.isEmpty, let plat = MediaPlatform(rawValue: platformName) {
                selectedPlatform = plat
            }
        }
        .onChange(of: selectedPlatform) { _, newPlat in
            platformName = newPlat.rawValue
        }
        .task { await loadDefaultSource() }    }


    @ViewBuilder
    private var nativeLiveView: some View {
        switch selectedPlatform {
        case .bilibili: LiveRoomsView(platform: .bilibili)
        case .douyu: LiveRoomsView(platform: .douyu)
        default: EmptyView()
        }
    }
    // MARK: - IPTV Content

    @ViewBuilder
    private var iptvContent: some View {
        if isLoading {
            VStack { Spacer(); ProgressView("加载直播源..."); Spacer() }
        } else if iptvChannels.isEmpty {
            VStack {
                Spacer()
                ContentUnavailableView("暂无直播频道", systemImage: "tv.slash",
                    description: Text("选择一个直播源加载频道列表"))
                Spacer()
            }
        } else {
            HSplitView {
                channelListView.frame(minWidth: 180, idealWidth: 220).background(.regularMaterial)
                VStack {
                    if playerViewModel.isPresentingPlayer && playerViewModel.currentItem != nil {
                        HStack {
                            Image(systemName: "play.tv").foregroundStyle(.orange)
                            Text(playerViewModel.currentItem?.name ?? "").font(.headline).lineLimit(1)
                            Spacer()
                            Text("直播中").font(.caption).foregroundStyle(.green)
                        }
                        .padding(.horizontal, 12).padding(.vertical, 6).background(.regularMaterial)
                    }
                    Spacer()
                    if !playerViewModel.isPresentingPlayer || playerViewModel.currentItem == nil {
                        ContentUnavailableView("选择频道", systemImage: "tv",
                            description: Text("从左侧列表选择频道开始播放"))
                    } else {
                        ContentUnavailableView("正在播放", systemImage: "play.rectangle.fill",
                            description: Text("在首页播放器中观看"))
                    }
                    Spacer()
                }
            }
        }
    }

    @ViewBuilder
    private var channelListView: some View {
        VStack(spacing: 0) {
            Picker("源", selection: $selectedSource) {
                ForEach(M3UParser.builtInSources, id: \.name) { Text($0.name).tag($0.name) }
            }
            .pickerStyle(.menu).padding(.horizontal, 8).padding(.vertical, 6)
            .onChange(of: selectedSource) { _, s in Task { await loadSource(named: s) } }

            Divider()
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary).font(.caption)
                TextField("搜索频道", text: $searchText).textFieldStyle(.plain).font(.caption)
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
                        Circle()
                            .fill(playerViewModel.currentItem?.name == ch.name ? .orange : .secondary.opacity(0.3))
                            .frame(width: 6, height: 6)
                        Text(ch.name).font(.caption).lineLimit(1)
                    }
                }.buttonStyle(.plain)
            }
            .listStyle(.plain).scrollContentBackground(.hidden)
        }
    }

    private var filteredChannels: [M3UChannel] {
        let base = selectedGroup.flatMap { g in iptvChannels.filter { $0.groupTitle == g } } ?? iptvChannels
        return searchText.isEmpty ? base : base.filter { $0.name.localizedCaseInsensitiveContains(searchText) }
    }

    private func playChannel(_ ch: M3UChannel) {
        AppLogger.log("IPTV play: \(ch.name)")
        let episode = Episode(name: ch.name, url: ch.url)
        let source = PlaySource(name: "IPTV", sourceKey: "iptv-\(selectedSource)", episodes: [episode])
        let item = MediaItem(id: ch.name, name: ch.name, cover: ch.tvgLogo ?? "",
                             year: nil, area: nil, type: "直播",
                             sourceKey: source.sourceKey ?? "", remarks: nil)
        playerViewModel.play(item: item, source: source, episode: episode, url: ch.url)
    }

    private func loadBundledData() {
        let channels = M3UParser.loadBundled()
        iptvChannels = channels
        groupedChannels = groupChannels(channels)
    }

    private func loadSource(named name: String) async {
        if name.hasPrefix("📦") {
            isLoading = true
            loadBundledData()
            isLoading = false
            return
        }
        guard let src = M3UParser.builtInSources.first(where: { $0.name == name }),
              let url = URL(string: src.url) else { return }
        isLoading = true
        do {
            let channels = try await M3UParser.fetch(from: url)
            await MainActor.run {
                iptvChannels = channels
                groupedChannels = groupChannels(channels)
                isLoading = false
            }
        } catch {
            AppLogger.log("IPTV load failed: \(src.name) error=\(error)")
            await MainActor.run { isLoading = false }
        }
    }

    private func loadDefaultSource() async {
        if selectedSource.hasPrefix("📦") {
            loadBundledData()
        } else {
            await loadSource(named: selectedSource)
        }
    }

    private func groupChannels(_ channels: [M3UChannel]) -> [(String, [M3UChannel])] {
        let grouped = Dictionary(grouping: channels) { $0.groupTitle ?? "其他" }
        let order = grouped.keys.sorted { a, b in
            if a.hasPrefix("CCTV") && !b.hasPrefix("CCTV") { return true }
            if !a.hasPrefix("CCTV") && b.hasPrefix("CCTV") { return false }
            if a.contains("卫视") && !b.contains("卫视") { return true }
            if !a.contains("卫视") && b.contains("卫视") { return false }
            return a < b
        }
        return order.map { ($0, grouped[$0] ?? []) }
    }
}

// MARK: - Platforms

enum MediaPlatform: String, CaseIterable {

    /// All web-based platforms (excluding IPTV)
    static let webPlatforms: [MediaPlatform] = [.douyin, .huya, .wb]
    static let nativePlatforms: [MediaPlatform] = [.bilibili, .douyu]

    case iptv, douyin, huya, douyu, bilibili, wb

    var name: String {
        switch self {
        case .iptv: "直播"; case .douyin: "抖音"; case .huya: "虎牙"
        case .douyu: "斗鱼"; case .bilibili: "B站"; case .wb: "微博"
        }
    }
    var icon: String {
        switch self {
        case .iptv: "tv"; case .douyin: "music.note"; case .huya: "gamecontroller"
        case .douyu: "fish"; case .bilibili: "play.rectangle"; case .wb: "bubble.right"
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
        }
    }
}

// MARK: - WKWebView wrapper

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

        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator
        view.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"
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
            if scheme == "http" || scheme == "https" || scheme == "about" || scheme == "data" {
                if navigationAction.navigationType == .linkActivated {
                    decisionHandler(.cancel)
                    webView.load(URLRequest(url: navURL))
                    return
                }
                decisionHandler(.allow)
                return
            }
            decisionHandler(.cancel)
        }

        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let navURL = navigationAction.request.url { webView.load(URLRequest(url: navURL)) }
            return nil
        }
    }
}


// MARK: - Persistent WebView (pauses media when hidden)

struct PersistentWebView: View {
    let url: URL
    let isActive: Bool

    var body: some View {
        WebViewRepresentable(url: url, isActive: isActive)
            .opacity(isActive ? 1 : 0)
            .allowsHitTesting(isActive)
            .disabled(!isActive)
    }
}

struct WebViewRepresentable: NSViewRepresentable {
    let url: URL
    let isActive: Bool

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsAirPlayForMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        let prefs = WKWebpagePreferences()
        prefs.allowsContentJavaScript = true
        config.defaultWebpagePreferences = prefs

        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator
        view.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"
        view.load(URLRequest(url: url))
        return view
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {
        if nsView.url != url { nsView.load(URLRequest(url: url)) }
        // Pause media when hidden
        if !isActive {
            nsView.evaluateJavaScript("document.querySelectorAll('video,audio').forEach(e=>e.pause())", completionHandler: nil)
        }
    }

    class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let navURL = navigationAction.request.url else { decisionHandler(.cancel); return }
            let scheme = navURL.scheme?.lowercased() ?? ""
            if scheme == "http" || scheme == "https" || scheme == "about" || scheme == "data" {
                if navigationAction.navigationType == .linkActivated {
                    decisionHandler(.cancel)
                    webView.load(URLRequest(url: navURL))
                    return
                }
                decisionHandler(.allow)
                return
            }
            decisionHandler(.cancel)
        }
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let navURL = navigationAction.request.url { webView.load(URLRequest(url: navURL)) }
            return nil
        }
    }
}

// MARK: - Persistent WebView ZStack (keeps state across tab switches)

struct WebViewZStack: View {
    let selected: MediaPlatform

    var body: some View {
        ZStack {
            ForEach(MediaPlatform.webPlatforms, id: \.rawValue) { platform in
                PersistentWebView(url: platform.url, isActive: selected == platform)
            }
        }
    }
}
