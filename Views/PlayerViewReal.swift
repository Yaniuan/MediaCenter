import SwiftUI
import AVKit
import AppKit
import WebKit
import Observation

struct PlayerView: View {
    @Environment(PlayerViewModel.self) private var viewModel
    @Environment(FavoritesViewModel.self) private var favoritesViewModel
    @Environment(SourceManager.self) private var sourceManager
    @State private var subtitleViewModel = SubtitleViewModel()
    @State private var player = AVPlayer()
    @State private var playerError: String?
    @State private var timeObserver: Any?
    @State private var progressSaveTimer: Timer?
    @State private var timeoutTask: Task<Void, Never>?
    @State private var switchingSource = false
    @State private var isUserSeeking = false
    @State private var lastObserverTime: Double = 0
    @State private var statusObserver: NSKeyValueObservation?
    @State private var showEpisodePicker = false
    @State private var isManualEpisodeSwitch = false
    @State private var browserPlaybackController = BrowserPlaybackController()
    @State private var copiedBrowserInfoLabel: String?
    @AppStorage("autoSaveInterval") private var autoSaveInterval: Double = 5.0

    private let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"

    private var browserPlaybackURL: URL? {
        guard viewModel.requiresBrowserPlayback(for: viewModel.playUrl),
              let urlString = viewModel.playUrl else { return nil }
        return encodeURL(urlString)
    }

    private var browserPlaybackSourceLabel: String {
        let trimmedName = viewModel.currentSource?.name.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !trimmedName.isEmpty {
            return trimmedName
        }
        let sourceKey = viewModel.currentSource?.sourceKey ?? viewModel.currentItem?.sourceKey ?? ""
        if let provider = sourceManager.providers.find(by: sourceKey) {
            return provider.sourceName
        }
        return "当前线路"
    }

    private var browserPlaybackAddressSummary: String {
        guard let url = browserPlaybackController.currentURL ?? browserPlaybackURL else {
            return "准备打开网页播放页"
        }
        let host = url.host ?? url.absoluteString
        let path = url.path.removingPercentEncoding ?? url.path
        let query = (url.query?.removingPercentEncoding).flatMap { $0.isEmpty ? nil : $0 }

        var summary = host
        if !path.isEmpty, path != "/" {
            summary += path
        }
        if let query {
            let compactQuery = query.count > 36 ? String(query.prefix(36)) + "…" : query
            summary += "?\(compactQuery)"
        }
        return summary
    }

    private var browserPlaybackAddressToCopy: String? {
        (browserPlaybackController.currentURL ?? browserPlaybackURL)?.absoluteString
    }

    private var browserPlaybackSourceToCopy: String {
        browserPlaybackSourceLabel
    }

    var body: some View {
        ZStack {
            // Video layer
            if let webURL = browserPlaybackURL {
                EmbeddedBrowserPlaybackView(url: webURL, controller: browserPlaybackController)
            } else if playerError != nil {
                errorOverlay(playerError!)
            } else {
                AVPlayerViewControllerWrapper(player: player)
            }

            // Subtitle overlay
            if viewModel.playUrl != nil, browserPlaybackURL == nil {
                SubtitleOverlayView(
                    viewModel: subtitleViewModel,
                    currentTime: viewModel.currentTime
                )
                .allowsHitTesting(false)
            }

            // Switching indicator
            if switchingSource, browserPlaybackURL == nil {
                VStack {
                    ProgressView("切换播放源...")
                        .padding()
                        .background(.ultraThinMaterial)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    Spacer()
                }
                .padding(.top, 60)
            }

            // Top bar buttons (close, maximize, fullscreen)
            if viewModel.playUrl != nil {
                VStack {
                    HStack {
                        // Fullscreen toggle
                        Button {
                            NSApp.keyWindow?.toggleFullScreen(nil)
                        } label: {
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                                .font(.title3)
                                .foregroundStyle(.white.opacity(0.8))
                                .shadow(radius: 4)
                        }
                        .buttonStyle(.plain)
                        .help("全屏")

                        // Episode info + picker
                        if !viewModel.currentEpisodeName.isEmpty {
                            Button {
                                showEpisodePicker = true
                            } label: {
                                HStack(spacing: 4) {
                                    Text(formatEpisodeName(viewModel.currentEpisodeName))
                                        .font(.caption)
                                    Image(systemName: "chevron.down")
                                        .font(.caption2)
                                }
                                .foregroundStyle(.white.opacity(0.8))
                                .shadow(radius: 4)
                            }
                            .buttonStyle(.plain)
                            .popover(isPresented: $showEpisodePicker, arrowEdge: .bottom) {
                                episodePickerView
                            }
                        }

                        if browserPlaybackURL != nil {
                            Text("网页播放")
                                .font(.caption)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(.white.opacity(0.14))
                                .clipShape(Capsule())
                                .foregroundStyle(.white.opacity(0.85))
                        }

                        Spacer()

                        if browserPlaybackURL != nil {
                            HStack(spacing: 10) {
                                Button {
                                    browserPlaybackController.goBack()
                                } label: {
                                    Image(systemName: "chevron.left")
                                        .font(.body)
                                        .foregroundStyle(browserPlaybackController.canGoBack ? .white.opacity(0.85) : .white.opacity(0.35))
                                }
                                .buttonStyle(.plain)
                                .disabled(!browserPlaybackController.canGoBack)
                                .help("返回上一页")

                                Button {
                                    browserPlaybackController.reload()
                                } label: {
                                    Image(systemName: "arrow.clockwise")
                                        .font(.body)
                                        .foregroundStyle(.white.opacity(0.85))
                                }
                                .buttonStyle(.plain)
                                .help("刷新")

                                Button {
                                    browserPlaybackController.openInBrowser()
                                } label: {
                                    Image(systemName: "safari")
                                        .font(.body)
                                        .foregroundStyle(.white.opacity(0.85))
                                }
                                .buttonStyle(.plain)
                                .help("在浏览器中打开")
                            }
                        }

                        Button {
                            viewModel.stop()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.title2)
                                .foregroundStyle(.white.opacity(0.8))
                                .shadow(radius: 4)
                        }
                        .buttonStyle(.plain)
                        .keyboardShortcut(.escape, modifiers: [])
                        .keyboardShortcut("f", modifiers: [.command, .control])
                        .help("关闭")
                    }
                    .padding(.top, 16)
                    .padding(.horizontal, 16)

                    if browserPlaybackURL != nil {
                        HStack(spacing: 10) {
                            Label(browserPlaybackSourceLabel, systemImage: "dot.radiowaves.left.and.right")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.88))
                                .lineLimit(1)

                            Rectangle()
                                .fill(.white.opacity(0.16))
                                .frame(width: 1, height: 14)

                            Label(browserPlaybackAddressSummary, systemImage: "link")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.72))
                                .lineLimit(1)
                                .truncationMode(.middle)

                            Menu {
                                Button {
                                    copyBrowserPlaybackAddress()
                                } label: {
                                    Label("复制地址", systemImage: "link")
                                }

                                Button {
                                    copyBrowserPlaybackSourceName()
                                } label: {
                                    Label("复制线路名", systemImage: "dot.radiowaves.left.and.right")
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: copiedBrowserInfoLabel == nil ? "doc.on.doc" : "checkmark")
                                    Text(copiedBrowserInfoLabel ?? "复制")
                                }
                                .font(.caption)
                                .foregroundStyle(copiedBrowserInfoLabel == nil ? .white.opacity(0.82) : .green.opacity(0.95))
                            }
                            .menuStyle(.borderlessButton)
                            .help("复制地址或线路名")

                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(.white.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                    }

                    Spacer()
                }
            }

            // Controls
            if viewModel.isControlsVisible && viewModel.playUrl != nil && browserPlaybackURL == nil {
                VStack {
                    Spacer()
                    PlayerControlsView(subtitleViewModel: subtitleViewModel)
                }
                .transition(.opacity)
            }

            if browserPlaybackURL != nil {
                browserPlaybackStatusOverlay
            }
        }
        .background(.black)
        .focusable()
        .focusEffectDisabled()
        .onKeyPress(.space) {
            viewModel.togglePlayPause()
            return .handled
        }
        .onKeyPress(.rightArrow) {
            let newTime = min(viewModel.currentTime + 10, viewModel.totalTime)
            viewModel.seek(to: newTime)
            return .handled
        }
        .onKeyPress(.leftArrow) {
            let newTime = max(viewModel.currentTime - 10, 0)
            viewModel.seek(to: newTime)
            return .handled
        }
        .onKeyPress(.upArrow) {
            viewModel.setVolume(min(viewModel.volume + 0.05, 1.0))
            return .handled
        }
        .onKeyPress(.downArrow) {
            viewModel.setVolume(max(viewModel.volume - 0.05, 0.0))
            return .handled
        }
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.3)) {
                viewModel.toggleControls()
            }
        }
        .onAppear { setupPlayer() }
        .onDisappear { teardownPlayer() }
        .onChange(of: viewModel.playUrl) { _, newURL in
            timeoutTask?.cancel()
            playerError = nil
            switchingSource = false
            subtitleViewModel.clearSubtitles()
            if let urlStr = newURL, viewModel.requiresBrowserPlayback(for: urlStr) {
                player.pause()
                player.replaceCurrentItem(with: nil)
            } else if let urlStr = newURL, let url = encodeURL(urlStr) {
                play(url: url)
                if let item = viewModel.currentItem {
                    Task { await subtitleViewModel.searchOnlineSubtitles(name: item.name, year: item.year) }
                }
            } else if newURL != nil {
                playerError = "无效的播放地址"
            } else {
                player.pause()
                player.replaceCurrentItem(with: nil)
            }
        }
        .onChange(of: viewModel.isPlaying) { _, playing in
            playing ? player.play() : player.pause()
        }
        .onChange(of: viewModel.volume) { _, vol in player.volume = vol }
        .onChange(of: viewModel.rate) { _, rate in player.rate = rate }
        .onChange(of: viewModel.pendingSeek) { _, target in
            guard let t = target else { return }
            viewModel.pendingSeek = nil
            let seekTime = CMTime(seconds: t, preferredTimescale: 600)
            player.seek(to: seekTime, toleranceBefore: .zero, toleranceAfter: .zero)
        }
        .onChange(of: viewModel.volume) { _, vol in
            player.volume = vol
        }
    }

    @ViewBuilder
    private var browserPlaybackStatusOverlay: some View {
        if browserPlaybackController.isLoading {
            VStack(spacing: 12) {
                ProgressView()
                    .controlSize(.large)
                Text("网页播放加载中…")
                    .font(.callout)
                    .foregroundStyle(.white.opacity(0.9))
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .background(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 10))
        } else if let message = browserPlaybackController.lastErrorMessage {
            VStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.title2)
                    .foregroundStyle(.orange)
                Text("网页播放加载失败")
                    .font(.headline)
                    .foregroundStyle(.white)
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.75))
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                HStack(spacing: 10) {
                    Button {
                        browserPlaybackController.reload()
                    } label: {
                        Label("重试", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.borderedProminent)

                    Button {
                        browserPlaybackController.openInBrowser()
                    } label: {
                        Label("浏览器打开", systemImage: "safari")
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 18)
            .background(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }
    }

    // MARK: - URL Encoding

    private func encodeURL(_ raw: String) -> URL? {
        // 1. Try direct — Swift natively handles Chinese hostnames (→ Punycode)
        if let url = URL(string: raw) { return url }
        // 2. Fallback: encode only path+query, keep hostname as-is
        var enc = raw
        if let schemeEnd = raw.range(of: "://") {
            let afterScheme = raw[schemeEnd.upperBound...]
            if let pathStart = afterScheme.firstIndex(of: "/") {
                let hostPart = String(raw[...raw.index(before: pathStart)])
                let pathQuery = String(raw[pathStart...])
                var allowed = CharacterSet.urlPathAllowed
                allowed.insert(charactersIn: "?&=#%")
                if let encodedPath = pathQuery.addingPercentEncoding(withAllowedCharacters: allowed) {
                    enc = hostPart + encodedPath
                }
            }
        }
        return URL(string: enc)
    }

    // MARK: - Error Overlay

    private func errorOverlay(_ error: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "play.slash").font(.system(size: 40)).foregroundStyle(.secondary)
            Text("播放失败").font(.title2)
            Text(error).font(.callout).foregroundStyle(.secondary)
            if let url = viewModel.playUrl {
                Text(url).font(.caption2).foregroundStyle(.tertiary).lineLimit(2).multilineTextAlignment(.center)

                HStack(spacing: 12) {
                    // Try next source button
                    let remaining = viewModel.allSources.count - viewModel.triedSourceKeys.count
                    if viewModel.allSources.count > 1 {
                        HStack(spacing: 8) {
                            if remaining > 0 {
                                Button {
                                    Task { await tryNextSource() }
                                } label: {
                                    Label("切换源 (\(remaining))", systemImage: "arrow.triangle.2.circlepath")
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(.blue)
                            }
                            Button {
                                viewModel.triedSourceKeys = []
                                playerError = nil
                                Task { await tryNextSource() }
                            } label: {
                                Label("重试全部", systemImage: "arrow.counterclockwise")
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.green)
                        }
                    }

                    // Browser fallback
                    Button {
                        let sk = viewModel.currentSource?.sourceKey ?? viewModel.currentItem?.sourceKey ?? ""
                        let prov = sourceManager.providers.find(by: sk)
                        var finalURL = url
                        if let parser = prov?.parserURL, !parser.isEmpty {
                            finalURL = parser + (url.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? url)
                        }
                        if let u = URL(string: finalURL) {
                            NSWorkspace.shared.open(u)
                        }
                    } label: {
                        Label("在浏览器中观看", systemImage: "safari")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.ultraThinMaterial)
    }

    // MARK: - Playback

    private func play(url: URL) {
        AppLogger.log("play(url:) called: \(url.absoluteString.prefix(120))")

        // HEAD pre-check (log only, don't preempt — let AVPlayer try)
        Task {
            let status = await headCheck(url: url)
            AppLogger.log("play(url:) HEAD result: \(status)")
        }

        let headers: [String: String] = [
            "User-Agent": userAgent,
            "Referer": url.host.map { "https://\($0)/" } ?? "",
            "Accept": "*/*",
            "Accept-Language": "zh-CN,zh;q=0.9",
        ]
        let asset = AVURLAsset(url: url, options: ["AVURLAssetHTTPHeaderFieldsKey": headers])
        let item = AVPlayerItem(asset: asset)

        // Observe item status for auto-seek when ready
        statusObserver?.invalidate()
        statusObserver = item.observe(\.status, options: [.new]) { obsItem, _ in
            Task { @MainActor [self] in
                switch obsItem.status {
                case .failed:
                    let msg = obsItem.error?.localizedDescription ?? "无法加载视频流"
                    AppLogger.log("Player item failed (KVO): \(msg)")
                    timeoutTask?.cancel()
                    playerError = msg
                    if !switchingSource && !isManualEpisodeSwitch {
                        Task { await tryNextSource() }
                    }
                    isManualEpisodeSwitch = false
                    return
                case .readyToPlay:
                    break
                default:
                    return
                }
                AppLogger.log("Player item ready, checking for auto-seek")
                isManualEpisodeSwitch = false
                // Remember this source as the preferred one for future playback
                if let mediaItem = viewModel.currentItem, let src = viewModel.currentSource {
                    favoritesViewModel.savePreferredSource(mediaId: mediaItem.id, episodeNumber: extractEpisodeNumber(viewModel.currentEpisodeName), sourceKey: src.sourceKey ?? "")
                }
                var seekTarget: Double? = viewModel.pendingSeek
                if seekTarget == nil, let mediaItem = viewModel.currentItem {
                    if let progress = favoritesViewModel.getProgress(mediaId: mediaItem.id), progress.currentTime > 1 {
                        seekTarget = progress.currentTime
                    }
                }
                if let target = seekTarget, target > 0, obsItem.duration.seconds > 0 {
                    let seekTime = CMTime(seconds: target, preferredTimescale: 600)
                    await player.seek(to: seekTime, toleranceBefore: .zero, toleranceAfter: .zero)
                    viewModel.currentTime = target
                    viewModel.totalTime = obsItem.duration.seconds
                    AppLogger.log("Auto-seeked to \(target)s")
                }
                viewModel.pendingSeek = nil
            }
        }

        // 7-second timeout — let AVPlayer actually try to play
        timeoutTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 7_000_000_000)
            guard !Task.isCancelled else { return }
            if item.status != .readyToPlay && item.status != .failed {
                AppLogger.log("Player timeout after 7s")
                playerError = "视频加载超时，资源可能已失效"
                if !switchingSource && !isManualEpisodeSwitch {
                    Task { await tryNextSource() }
                }
                isManualEpisodeSwitch = false
            }
        }

        player.replaceCurrentItem(with: item)
        if viewModel.isPlaying { player.play() }
    }

    // MARK: - HEAD Check

    private func headCheck(url: URL) async -> Int {
        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        request.timeoutInterval = 3
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            return (response as? HTTPURLResponse)?.statusCode ?? 0
        } catch {
            return 0
        }
    }

    // MARK: - Auto Switch Source

    private func tryNextSource() async {
        guard !viewModel.allSources.isEmpty else { return }
        guard !switchingSource else { AppLogger.log("tryNextSource: already switching, skip"); return }

        switchingSource = true
        defer { switchingSource = false }

        let episodeIndex = extractEpisodeNumber(viewModel.currentEpisodeName)
        AppLogger.log("tryNextSource: episode=\(viewModel.currentEpisodeName) index=\(episodeIndex) tried=\(viewModel.triedSourceKeys.count)/\(viewModel.allSources.count)")

        for src in viewModel.allSources {
            let key = src.sourceKey ?? ""
            guard !viewModel.triedSourceKeys.contains(key) else { continue }

            // Find matching episode by index
            guard let ep = findEpisode(in: src, index: episodeIndex) else { continue }

            // Get provider for this source
            guard let provider = sourceManager.providers.find(by: key) else { continue }

            do {
                let resolvedURL = try await provider.getPlayUrl(episode: ep)
                let presentation = await PlayerViewModel.determinePlaybackPresentation(for: resolvedURL, provider: provider)
                let reachable = await PlayerViewModel.isResolvedPlaybackTargetReachable(resolvedURL, presentation: presentation)
                guard reachable else {
                    AppLogger.log("tryNextSource: skip [\(src.name.prefix(20))] unreachable target \(resolvedURL.prefix(100))")
                    _ = await MainActor.run { viewModel.triedSourceKeys.insert(key) }
                    continue
                }
                // Skip if this URL points to a previously failed CDN
                if let u = URL(string: resolvedURL), let host = u.host, viewModel.failedDomains.contains(host) {
                    AppLogger.log("tryNextSource: skip [\(src.name.prefix(20))] same dead CDN \(host)")
                    _ = await MainActor.run { viewModel.triedSourceKeys.insert(key) }
                    continue
                }
                if resolvedURL == viewModel.playUrl {
                    AppLogger.log("tryNextSource: skip [\(src.name.prefix(20))] same failed target")
                    _ = await MainActor.run { viewModel.triedSourceKeys.insert(key) }
                    continue
                }
                AppLogger.log("tryNextSource: switched to [\(src.name.prefix(20))] \(resolvedURL.prefix(100))")

                await MainActor.run {
                    viewModel.triedSourceKeys.insert(key)
                    viewModel.updateResolvedPlayback(
                        url: resolvedURL,
                        source: src,
                        episode: ep,
                        presentation: presentation
                    )
                    playerError = nil
                }
                return
            } catch {
                AppLogger.log("tryNextSource: \(src.name.prefix(20)) getPlayUrl failed: \(error)")
                _ = await MainActor.run { viewModel.triedSourceKeys.insert(key) }
            }
        }

        // All sources exhausted
        AppLogger.log("tryNextSource: ALL sources exhausted")
        await MainActor.run {
            if playerError == nil {
                playerError = "所有播放源均不可用"
            }
        }
    }

    private let chineseNumbers = ["零", "一", "二", "三", "四", "五", "六", "七", "八", "九", "十"]

    private func formatEpisodeName(_ name: String) -> String {
        let num = extractEpisodeNumber(name)
        guard num > 0 else { return name }
        return "第\(toChineseNumber(num))集"
    }

    private func toChineseNumber(_ n: Int) -> String {
        if n <= 10 { return chineseNumbers[n] }
        if n < 20 { return "十\(chineseNumbers[n % 10])" }
        if n < 100 {
            let tens = n / 10
            let ones = n % 10
            if ones == 0 { return "\(chineseNumbers[tens])十" }
            return "\(chineseNumbers[tens])十\(chineseNumbers[ones])"
        }
        return "\(n)"
    }

    private func extractEpisodeNumber(_ name: String) -> Int {
        // If name looks like a URL, extract episode number from fragment or filename
        var searchName = name
        if name.hasPrefix("http") {
            // Try to extract from fragment like "...m3u8#第02集"
            if let fragmentStart = name.range(of: "#") {
                searchName = String(name[fragmentStart.upperBound...])
            } else {
                // Try filename: ".../EP02.mp4" or ".../index.m3u8"
                let filename = (name as NSString).lastPathComponent
                searchName = filename
            }
        }
        // Extract digits from names like "第1集", "第01集", "EP02", "02"
        let digits = searchName.compactMap { $0.isNumber ? String($0) : nil }.joined()
        return Int(digits) ?? 0
    }

    private func findEpisode(in source: PlaySource, index: Int) -> Episode? {
        guard index > 0 else { return source.episodes.first }
        for ep in source.episodes {
            if extractEpisodeNumber(ep.name) == index { return ep }
        }
        // No fallback: only exact episode number matches
        // to prevent wrong episode auto-switching
        return nil
    }

    // MARK: - Episode Picker

    private var episodePickerView: some View {
        // Deduplicate by episode number to avoid repeats across sources
        var seen = Set<Int>()
        let allEpisodes = viewModel.allSources
            .flatMap { $0.episodes }
            .filter { seen.insert(extractEpisodeNumber($0.name)).inserted }
            .sorted { extractEpisodeNumber($0.name) < extractEpisodeNumber($1.name) }

        return VStack(spacing: 0) {
            Text("选集").font(.headline).padding(.vertical, 8)
            Divider()
            if allEpisodes.isEmpty {
                Text("暂无剧集").font(.caption).foregroundStyle(.secondary).padding()
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(allEpisodes, id: \.name) { ep in
                            Button {
                                showEpisodePicker = false
                                playEpisode(ep)
                            } label: {
                                HStack {
                                    Text(formatEpisodeName(ep.name))
                                        .font(.body)
                                    Spacer()
                                    if extractEpisodeNumber(ep.name) == extractEpisodeNumber(viewModel.currentEpisodeName) {
                                        Image(systemName: "checkmark")
                                            .foregroundStyle(.orange)
                                    }
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            Divider()
                        }
                    }
                }
                .frame(maxHeight: 300)
            }
        }
        .frame(width: 200)
    }

    private func playEpisode(_ episode: Episode) {
        // Find all sources that have this episode number
        let epNum = extractEpisodeNumber(episode.name)
        let matchingSources = viewModel.allSources.filter { src in
            src.episodes.contains(where: { extractEpisodeNumber($0.name) == epNum })
        }
        guard !matchingSources.isEmpty else { return }

        isManualEpisodeSwitch = true
        Task {
            // Try each source until one resolves a playable URL
            for src in matchingSources {
                // Get the actual episode from this source (not the generic one)
                guard let srcEpisode = src.episodes.first(where: { extractEpisodeNumber($0.name) == epNum }) else { continue }
                let key = src.sourceKey ?? ""
                var url = srcEpisode.url
                var presentation: PlayerViewModel.PlaybackPresentation = .video
                if let provider = sourceManager.providers.find(by: key) {
                    if let resolved = try? await provider.getPlayUrl(episode: srcEpisode) {
                        url = resolved
                    }
                    presentation = await PlayerViewModel.determinePlaybackPresentation(for: url, provider: provider)
                } else {
                    presentation = await PlayerViewModel.determinePlaybackPresentation(for: url, provider: nil)
                }
                let reachable = await PlayerViewModel.isResolvedPlaybackTargetReachable(url, presentation: presentation)
                guard reachable else {
                    AppLogger.log("playEpisode: skip unreachable target \(url.prefix(100))")
                    continue
                }
                // Quick HEAD check to see if this URL might work
                let status = await headCheck(urlString: url)
                AppLogger.log("playEpisode: [\(src.name.prefix(20))] \(episode.name) HEAD=\(status)")
                if status == 200 || status == 0 {
                    // status 0 means HEAD failed but GET might work (some servers reject HEAD)
                    await MainActor.run {
                        viewModel.triedSourceKeys = []
                        viewModel.failedDomains = []
                        viewModel.updateResolvedPlayback(
                            url: url,
                            source: src,
                            episode: srcEpisode,
                            presentation: presentation
                        )
                        AppLogger.log("Switched to episode: \(episode.name) via \(src.name.prefix(20))")
                    }
                    return
                }
            }
            // All sources failed HEAD check, try first source anyway (may work)
            if let firstSrc = matchingSources.first {
                let fallbackPresentation = await PlayerViewModel.determinePlaybackPresentation(for: episode.url, provider: sourceManager.providers.find(by: firstSrc.sourceKey ?? ""))
                await MainActor.run {
                    viewModel.triedSourceKeys = []
                    viewModel.failedDomains = []
                    viewModel.updateResolvedPlayback(
                        url: episode.url,
                        source: firstSrc,
                        episode: episode,
                        presentation: fallbackPresentation
                    )
                    AppLogger.log("Switch episode (fallback): \(episode.name)")
                }
            }
        }
    }

    private func headCheck(urlString: String) async -> Int {
        guard let u = encodeURL(urlString) else { return 0 }
        var request = URLRequest(url: u)
        request.httpMethod = "HEAD"
        request.timeoutInterval = 3
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            return (response as? HTTPURLResponse)?.statusCode ?? 0
        } catch {
            return 0
        }
    }

    // MARK: - Setup / Teardown

    private func setupPlayer() {
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.5, preferredTimescale: 600),
            queue: .main
        ) { time in
            Task { @MainActor in
                viewModel.currentTime = time.seconds
                if let d = player.currentItem?.duration, d.isValid {
                    viewModel.totalTime = d.seconds
                }
            }
        }
        startProgressTimer()
        if let item = viewModel.currentItem {
            Task { await subtitleViewModel.searchOnlineSubtitles(name: item.name, year: item.year) }
        }
        // Handle case where playUrl was set before the sheet appeared
        if let urlStr = viewModel.playUrl, viewModel.requiresBrowserPlayback(for: urlStr) {
            AppLogger.log("setupPlayer: embedded browser playback source detected")
            player.pause()
            player.replaceCurrentItem(with: nil)
        } else if let urlStr = viewModel.playUrl, let url = encodeURL(urlStr) {
            AppLogger.log("setupPlayer: playUrl already set, starting playback")
            play(url: url)
        }
    }

    private func teardownPlayer() {
        timeoutTask?.cancel()
        statusObserver?.invalidate()
        statusObserver = nil
        if let obs = timeObserver { player.removeTimeObserver(obs); timeObserver = nil }
        stopProgressTimer()
        player.pause()
        player.replaceCurrentItem(with: nil)
        subtitleViewModel.clearSubtitles()
        if let item = viewModel.currentItem, viewModel.currentTime > 0 {
            favoritesViewModel.saveProgress(mediaId: item.id, currentTime: viewModel.currentTime, totalTime: viewModel.totalTime)
            favoritesViewModel.updateHistoryProgress(
                mediaId: item.id, currentTime: viewModel.currentTime, totalTime: viewModel.totalTime
            )
        }
    }

    private func startProgressTimer() {
        progressSaveTimer = Timer.scheduledTimer(withTimeInterval: autoSaveInterval, repeats: true) { _ in
            Task { @MainActor in
                guard viewModel.isPlaying, let item = viewModel.currentItem, viewModel.currentTime > 0 else { return }
                favoritesViewModel.saveProgress(mediaId: item.id, currentTime: viewModel.currentTime, totalTime: viewModel.totalTime)
                favoritesViewModel.updateHistoryProgress(
                    mediaId: item.id, currentTime: viewModel.currentTime, totalTime: viewModel.totalTime
                )
            }
        }
    }

    private func stopProgressTimer() {
        progressSaveTimer?.invalidate()
        progressSaveTimer = nil
    }

    private func copyBrowserPlaybackAddress() {
        guard let address = browserPlaybackAddressToCopy else { return }
        copyToPasteboard(address, label: "已复制地址")
    }

    private func copyBrowserPlaybackSourceName() {
        copyToPasteboard(browserPlaybackSourceToCopy, label: "已复制线路")
    }

    private func copyToPasteboard(_ value: String, label: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(value, forType: .string)
        copiedBrowserInfoLabel = label

        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            copiedBrowserInfoLabel = nil
        }
    }
}

@MainActor
@Observable
final class BrowserPlaybackController {
    private weak var webView: WKWebView?
    var currentURL: URL?
    var canGoBack = false
    var isLoading = false
    var lastErrorMessage: String?

    func attach(_ webView: WKWebView) {
        self.webView = webView
        sync(from: webView)
    }

    func sync(from webView: WKWebView) {
        currentURL = webView.url
        canGoBack = webView.canGoBack
    }

    func startLoading() {
        isLoading = true
        lastErrorMessage = nil
    }

    func finishLoading() {
        isLoading = false
        lastErrorMessage = nil
    }

    func failLoading(_ message: String) {
        isLoading = false
        lastErrorMessage = message
    }

    func reload() {
        startLoading()
        webView?.reload()
    }

    func goBack() {
        guard let webView, webView.canGoBack else { return }
        webView.goBack()
    }

    func openInBrowser() {
        guard let url = currentURL ?? webView?.url else { return }
        NSWorkspace.shared.open(url)
    }
}

struct EmbeddedBrowserPlaybackView: NSViewRepresentable {
    let url: URL
    let controller: BrowserPlaybackController

    func makeCoordinator() -> Coordinator {
        Coordinator(controller: controller)
    }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsAirPlayForMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        let prefs = WKWebpagePreferences()
        prefs.allowsContentJavaScript = true
        config.defaultWebpagePreferences = prefs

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
        controller.attach(view)
        controller.startLoading()
        view.load(URLRequest(url: url))
        return view
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {
        controller.attach(nsView)
        if nsView.url != url {
            controller.startLoading()
            nsView.load(URLRequest(url: url))
        } else {
            controller.sync(from: nsView)
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        let controller: BrowserPlaybackController

        init(controller: BrowserPlaybackController) {
            self.controller = controller
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let navURL = navigationAction.request.url else {
                decisionHandler(.cancel)
                return
            }
            let scheme = navURL.scheme?.lowercased() ?? ""
            if ["http", "https", "about", "data", "blob", "file"].contains(scheme) {
                decisionHandler(.allow)
                return
            }
            if scheme != "" && scheme != "javascript" {
                NSWorkspace.shared.open(navURL)
            }
            decisionHandler(.cancel)
        }

        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let targetURL = navigationAction.request.url {
                webView.load(URLRequest(url: targetURL))
            }
            return nil
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            controller.sync(from: webView)
            controller.finishLoading()
        }

        func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
            controller.sync(from: webView)
            controller.startLoading()
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            controller.sync(from: webView)
            controller.startLoading()
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            controller.sync(from: webView)
            let nsError = error as NSError
            if nsError.code == NSURLErrorCancelled { return }
            controller.failLoading(error.localizedDescription)
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            controller.sync(from: webView)
            let nsError = error as NSError
            if nsError.code == NSURLErrorCancelled { return }
            controller.failLoading(error.localizedDescription)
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

// MARK: - Video View via NSViewRepresentable with AVPlayerLayer

struct AVPlayerViewControllerWrapper: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> PlayerLayerView {
        let view = PlayerLayerView()
        view.player = player
        return view
    }

    func updateNSView(_ nsView: PlayerLayerView, context: Context) {
        if nsView.player !== player {
            nsView.player = player
        }
    }
}

/// NSView whose backing layer is an AVPlayerLayer — the most direct approach
final class PlayerLayerView: NSView {
    override init(frame: NSRect) {
        super.init(frame: frame)
        self.wantsLayer = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func makeBackingLayer() -> CALayer {
        let layer = AVPlayerLayer()
        layer.videoGravity = .resizeAspect
        layer.backgroundColor = NSColor.black.cgColor
        return layer
    }

    var player: AVPlayer? {
        get { (self.layer as? AVPlayerLayer)?.player }
        set {
            (self.layer as? AVPlayerLayer)?.player = newValue
            (self.layer as? AVPlayerLayer)?.videoGravity = .resizeAspect
        }
    }
}
