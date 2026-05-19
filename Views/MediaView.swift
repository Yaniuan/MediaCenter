import SwiftUI
import WebKit

// MARK: - Media Tab View

struct MediaView: View {
    @Environment(PlayerViewModel.self) private var playerViewModel
    @State private var selectedPlatform: MediaPlatform = .iptv
    @State private var iptvChannels: [M3UChannel] = []
    @State private var selectedSource: String = M3UParser.builtInSources.first?.name ?? ""
    @State private var isLoading = false
    @State private var groupedChannels: [(String, [M3UChannel])] = []
    @State private var selectedGroup: String?
    @State private var searchText = ""

    var body: some View {
        VStack(spacing: 0) {
            // Platform picker
            Picker("平台", selection: $selectedPlatform) {
                ForEach(MediaPlatform.allCases, id: \.self) { platform in
                    Label(platform.name, systemImage: platform.icon)
                        .tag(platform)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            Divider()

            // Content
            if selectedPlatform == .iptv {
                iptvContent
            } else {
                WebView(url: selectedPlatform.url)
            }
        }
        .task { await loadDefaultSource() }
    }

    // MARK: - IPTV Content

    @ViewBuilder
    private var iptvContent: some View {
        if isLoading {
            VStack {
                Spacer()
                ProgressView("加载直播源...")
                Spacer()
            }
        } else if iptvChannels.isEmpty {
            VStack {
                Spacer()
                ContentUnavailableView(
                    "暂无直播频道",
                    systemImage: "tv.slash",
                    description: Text("选择一个直播源加载频道列表")
                )
                Spacer()
            }
        } else {
            HSplitView {
                // Channel list (left)
                channelListView
                    .frame(minWidth: 180, idealWidth: 220)
                    .background(.regularMaterial)

                // Player hint (right)
                VStack {
                    if playerViewModel.isPresentingPlayer && playerViewModel.currentItem != nil {
                        HStack {
                            Image(systemName: "play.tv")
                                .foregroundStyle(.orange)
                            Text(playerViewModel.currentItem?.name ?? "正在播放")
                                .font(.headline)
                                .lineLimit(1)
                            Spacer()
                            Text("直播中")
                                .font(.caption)
                                .foregroundStyle(.green)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(.regularMaterial)
                    }
                    Spacer()
                    if !playerViewModel.isPresentingPlayer || playerViewModel.currentItem == nil {
                        ContentUnavailableView(
                            "选择频道",
                            systemImage: "tv",
                            description: Text("从左侧列表选择电视频道开始播放")
                        )
                    } else {
                        ContentUnavailableView(
                            "正在播放",
                            systemImage: "play.rectangle.fill",
                            description: Text("在首页播放器中观看")
                        )
                    }
                    Spacer()
                }
            }
        }
    }

    // MARK: - Channel List

    @ViewBuilder
    private var channelListView: some View {
        VStack(spacing: 0) {
            // Source picker
            Picker("源", selection: $selectedSource) {
                ForEach(M3UParser.builtInSources, id: \.name) { src in
                    Text(src.name).tag(src.name)
                }
            }
            .pickerStyle(.menu)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .onChange(of: selectedSource) { _, newSource in
                Task { await loadSource(named: newSource) }
            }

            Divider()

            // Search field
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .font(.caption)
                TextField("搜索频道", text: $searchText)
                    .textFieldStyle(.plain)
                    .font(.caption)
                if !searchText.isEmpty {
                    Button { searchText = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)

            Divider()

            // Group tabs
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    Button("全部") { selectedGroup = nil }
                        .font(.caption)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(selectedGroup == nil ? Color.accentColor : Color.secondary.opacity(0.2))
                        .clipShape(Capsule())
                        .buttonStyle(.plain)

                    ForEach(groupedChannels.map(\.0), id: \.self) { group in
                        Button(group) { selectedGroup = group }
                            .font(.caption)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(selectedGroup == group ? Color.accentColor : Color.secondary.opacity(0.2))
                            .clipShape(Capsule())
                            .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
            }

            Divider()

            // Channel list
            List(filteredChannels, id: \.id) { channel in
                Button {
                    playChannel(channel)
                } label: {
                    HStack {
                        Circle()
                            .fill(playerViewModel.currentItem?.name == channel.name ? Color.orange : Color.secondary.opacity(0.3))
                            .frame(width: 6, height: 6)
                        Text(channel.name)
                            .font(.caption)
                            .lineLimit(1)
                    }
                }
                .buttonStyle(.plain)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
        }
    }

    // MARK: - Filtered Channels

    private var filteredChannels: [M3UChannel] {
        let base: [M3UChannel]
        if let group = selectedGroup {
            base = iptvChannels.filter { $0.groupTitle == group }
        } else {
            base = iptvChannels
        }

        if searchText.isEmpty { return base }
        return base.filter { $0.name.localizedCaseInsensitiveContains(searchText) }
    }

    // MARK: - Actions

    private func playChannel(_ channel: M3UChannel) {
        guard let url = URL(string: channel.url) else { return }
        AppLogger.log("IPTV play: \(channel.name) -> \(channel.url)")

        let episode = Episode(name: channel.name, url: channel.url)
        let source = PlaySource(name: "IPTV", sourceKey: "iptv-\(selectedSource)", episodes: [episode])
        let item = MediaItem(id: channel.name, name: channel.name, cover: channel.tvgLogo ?? "",
                             year: nil, area: nil, type: "直播",
                             sourceKey: source.sourceKey ?? "", remarks: nil)

        playerViewModel.play(item: item, source: source, episode: episode, url: channel.url)
    }

    private func loadSource(named name: String) async {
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
            AppLogger.log("IPTV load failed: \(src.name) error=\(error.localizedDescription)")
            await MainActor.run { isLoading = false }
        }
    }

    private func loadDefaultSource() async {
        await loadSource(named: selectedSource)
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

enum MediaPlatform: CaseIterable {
    case iptv
    case douyin
    case huya
    case douyu
    case bilibili
    case wb

    var name: String {
        switch self {
        case .iptv: "直播"
        case .douyin: "抖音"
        case .huya: "虎牙"
        case .douyu: "斗鱼"
        case .bilibili: "B站"
        case .wb: "微博"
        }
    }

    var icon: String {
        switch self {
        case .iptv: "tv"
        case .douyin: "music.note"
        case .huya: "gamecontroller"
        case .douyu: "fish"
        case .bilibili: "play.rectangle"
        case .wb: "bubble.right"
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

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsAirPlayForMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []

        let prefs = WKWebpagePreferences()
        prefs.allowsContentJavaScript = true
        config.defaultWebpagePreferences = prefs

        let view = WKWebView(frame: .zero, configuration: config)
        view.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"
        view.load(URLRequest(url: url))
        return view
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {
        if nsView.url != url {
            nsView.load(URLRequest(url: url))
        }
    }
}
