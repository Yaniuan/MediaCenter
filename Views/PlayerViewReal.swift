#if canImport(VLCKit)

import SwiftUI
import VLCKit

struct PlayerView: View {
    @Environment(PlayerViewModel.self) private var viewModel
    @State private var subtitleViewModel = SubtitleViewModel()

    var body: some View {
        ZStack {
            if let url = viewModel.playUrl, let videoURL = URL(string: url) {
                VLCPlayerRepresentable(
                    url: videoURL,
                    isPlaying: viewModel.isPlaying,
                    currentTime: $viewModel.currentTime,
                    totalTime: $viewModel.totalTime,
                    volume: $viewModel.volume,
                    rate: $viewModel.rate
                )
                .edgesIgnoringSafeArea(.all)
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
}

struct VLCPlayerRepresentable: NSViewRepresentable {
    let url: URL
    let isPlaying: Bool
    @Binding var currentTime: Double
    @Binding var totalTime: Double
    @Binding var volume: Float
    @Binding var rate: Float

    func makeNSView(context: Context) -> VLCVideoView {
        let videoView = VLCVideoView()
        videoView.backColor = NSColor.black

        let mediaPlayer = VLCMediaPlayer()
        mediaPlayer.drawable = videoView
        mediaPlayer.media = VLCMedia(url: url)

        context.coordinator.mediaPlayer = mediaPlayer
        mediaPlayer.delegate = context.coordinator

        mediaPlayer.play()
        return videoView
    }

    func updateNSView(_ nsView: VLCVideoView, context: Context) {
        guard let player = context.coordinator.mediaPlayer else { return }

        if isPlaying {
            if !player.isPlaying { player.play() }
        } else {
            if player.isPlaying { player.pause() }
        }

        if player.audio.volume != Int32(volume * 100) {
            player.audio.volume = Int32(volume * 100)
        }

        if player.rate != rate {
            player.rate = rate
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(currentTime: $currentTime, totalTime: $totalTime)
    }

    class Coordinator: NSObject, VLCMediaPlayerDelegate {
        var mediaPlayer: VLCMediaPlayer?
        @Binding var currentTime: Double
        @Binding var totalTime: Double

        init(currentTime: Binding<Double>, totalTime: Binding<Double>) {
            _currentTime = currentTime
            _totalTime = totalTime
        }

        func mediaPlayerTimeChanged(_ notification: Notification) {
            guard let player = mediaPlayer else { return }
            currentTime = player.time.doubleValue / 1000.0
            totalTime = player.media?.length.doubleValue ?? 0 / 1000.0
        }
    }
}

#endif
