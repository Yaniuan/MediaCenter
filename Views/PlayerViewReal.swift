import SwiftUI
import AVKit

struct PlayerView: View {
    @Environment(PlayerViewModel.self) private var viewModel
    @Environment(FavoritesViewModel.self) private var favoritesViewModel
    @State private var subtitleViewModel = SubtitleViewModel()
    @State private var avPlayer: AVPlayer?
    @State private var playerError: String?
    @State private var progressSaveTimer: Timer?

    private let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"

    var body: some View {
        ZStack {
            // Video layer
            if let url = viewModel.playUrl, let videoURL = URL(string: url) {
                if let error = playerError {
                    errorOverlay(error)
                } else {
                    avPlayerView(videoURL: videoURL)
                }
            } else {
                ContentUnavailableView(
                    "未选择影片",
                    systemImage: "play.slash",
                    description: Text("从详情页选择剧集开始播放")
                )
            }

            // Subtitle overlay (between video and controls)
            if viewModel.playUrl != nil {
                SubtitleOverlayView(
                    viewModel: subtitleViewModel,
                    currentTime: viewModel.currentTime
                )
                .allowsHitTesting(false)
            }

            // Controls (topmost)
            if viewModel.isControlsVisible && viewModel.playUrl != nil {
                VStack {
                    Spacer()
                    PlayerControlsView(subtitleViewModel: subtitleViewModel)
                }
                .transition(.opacity)
            }
        }
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.3)) {
                viewModel.toggleControls()
            }
        }
        .onAppear {
            startProgressTimer()
            // Auto-search subtitles if we have item info
            if let item = viewModel.currentItem {
                Task {
                    await subtitleViewModel.searchOnlineSubtitles(
                        name: item.name,
                        year: item.year
                    )
                }
            }
        }
        .onDisappear {
            stopProgressTimer()
            avPlayer?.pause()
            avPlayer = nil
            playerError = nil
            subtitleViewModel.clearSubtitles()
            // Final progress save
            if let item = viewModel.currentItem, viewModel.currentTime > 0 {
                favoritesViewModel.saveProgress(
                    mediaId: item.id,
                    currentTime: viewModel.currentTime,
                    totalTime: viewModel.totalTime
                )
            }
        }
        .onChange(of: viewModel.playUrl) { _, newURL in
            avPlayer?.pause()
            avPlayer = nil
            playerError = nil
            subtitleViewModel.clearSubtitles()
            if let urlStr = newURL, let url = URL(string: urlStr) {
                createPlayer(for: url)
                // Auto-search for new content
                if let item = viewModel.currentItem {
                    Task {
                        await subtitleViewModel.searchOnlineSubtitles(
                            name: item.name,
                            year: item.year
                        )
                    }
                }
            }
        }
    }

    // MARK: - Error Overlay

    private func errorOverlay(_ error: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "play.slash").font(.system(size: 40)).foregroundStyle(.secondary)
            Text("播放失败").font(.title2)
            Text(error).font(.callout).foregroundStyle(.secondary)
            if let url = viewModel.playUrl {
                Text(url).font(.caption2).foregroundStyle(.tertiary).lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.ultraThinMaterial)
    }

    // MARK: - AVPlayer

    private func createPlayer(for url: URL) {
        let headers: [String: String] = [
            "User-Agent": userAgent,
            "Referer": url.host.map { "https://\($0)/" } ?? "",
            "Accept": "*/*",
            "Accept-Language": "zh-CN,zh;q=0.9",
        ]

        let asset = AVURLAsset(
            url: url,
            options: [
                "AVURLAssetHTTPHeaderFieldsKey": headers,
                "AVURLAssetOutOfBandMIMETypeKey": "application/vnd.apple.mpegURL",
            ]
        )

        let playerItem = AVPlayerItem(asset: asset)

        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if playerItem.status == .failed {
                playerError = playerItem.error?.localizedDescription ?? "无法加载视频流"
                AppLogger.log("Player error: \(playerError ?? "unknown")")
            }
        }

        NotificationCenter.default.addObserver(
            forName: .AVPlayerItemFailedToPlayToEndTime,
            object: playerItem,
            queue: .main
        ) { note in
            if let error = note.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error {
                playerError = error.localizedDescription
                AppLogger.log("Player failed to end: \(error)")
            }
        }

        let player = AVPlayer(playerItem: playerItem)
        avPlayer = player
        if viewModel.isPlaying { player.play() }

        player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.5, preferredTimescale: 600),
            queue: .main
        ) { [weak viewModel] time in
            guard let vm = viewModel else { return }
            vm.currentTime = time.seconds
            if let duration = player.currentItem?.duration, duration.isValid {
                vm.totalTime = duration.seconds
            }
        }
    }

    @ViewBuilder
    private func avPlayerView(videoURL: URL) -> some View {
        AVPlayerViewRepresentable(
            player: avPlayer ?? {
                let p = AVPlayer()
                createPlayer(for: videoURL)
                return avPlayer ?? p
            }(),
            isPlaying: viewModel.isPlaying
        )
        .edgesIgnoringSafeArea(.all)
        .onChange(of: viewModel.isPlaying) { _, playing in
            playing ? avPlayer?.play() : avPlayer?.pause()
        }
        .onChange(of: viewModel.volume) { _, vol in
            avPlayer?.volume = vol
        }
        .onChange(of: viewModel.rate) { _, rate in
            avPlayer?.rate = rate
        }
    }

    // MARK: - Progress Timer

    private func startProgressTimer() {
        progressSaveTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { _ in
            Task { @MainActor in
                guard viewModel.isPlaying,
                      let item = viewModel.currentItem,
                      viewModel.currentTime > 0 else { return }
                favoritesViewModel.saveProgress(
                    mediaId: item.id,
                    currentTime: viewModel.currentTime,
                    totalTime: viewModel.totalTime
                )
            }
        }
    }

    private func stopProgressTimer() {
        progressSaveTimer?.invalidate()
        progressSaveTimer = nil
    }
}

// MARK: - AVPlayer NSViewRepresentable

struct AVPlayerViewRepresentable: NSViewRepresentable {
    let player: AVPlayer
    let isPlaying: Bool

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.player = player
        view.controlsStyle = .none
        if isPlaying { player.play() }
        return view
    }

    func updateNSView(_ nsView: AVPlayerView, context: Context) {
        if nsView.player !== player { nsView.player = player }
        if isPlaying && player.rate == 0 { player.play() }
        else if !isPlaying && player.rate > 0 { player.pause() }
    }
}
