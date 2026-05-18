import SwiftUI
import AVKit

#if canImport(VLCKit)
import VLCKit
#endif

struct PlayerView: View {
    @Environment(PlayerViewModel.self) private var viewModel
    @State private var subtitleViewModel = SubtitleViewModel()
    @State private var avPlayer: AVPlayer?

    var body: some View {
        ZStack {
            if let url = viewModel.playUrl, let videoURL = URL(string: url) {
                #if canImport(VLCKit)
                VLCPlayerRepresentable(
                    url: videoURL,
                    isPlaying: viewModel.isPlaying,
                    currentTime: $viewModel.currentTime,
                    totalTime: $viewModel.totalTime,
                    volume: $viewModel.volume,
                    rate: $viewModel.rate
                )
                .edgesIgnoringSafeArea(.all)
                #else
                avPlayerView(videoURL: videoURL)
                #endif
            } else {
                ContentUnavailableView(
                    "未选择影片",
                    systemImage: "play.slash",
                    description: Text("从详情页选择剧集开始播放")
                )
            }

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
    }

    @ViewBuilder
    private func avPlayerView(videoURL: URL) -> some View {
        AVPlayerViewRepresentable(
            player: avPlayer ?? AVPlayer(url: videoURL),
            isPlaying: viewModel.isPlaying
        )
        .edgesIgnoringSafeArea(.all)
        .onAppear {
            let player = AVPlayer(url: videoURL)
            avPlayer = player
            if viewModel.isPlaying { player.play() }
            player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.5, preferredTimescale: 600), queue: .main) { time in
                viewModel.currentTime = time.seconds
                if let duration = player.currentItem?.duration, duration.isValid {
                    viewModel.totalTime = duration.seconds
                }
            }
        }
        .onDisappear {
            avPlayer?.pause()
            avPlayer = nil
        }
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
