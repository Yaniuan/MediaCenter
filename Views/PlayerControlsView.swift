import SwiftUI

struct PlayerControlsView: View {
    @Environment(PlayerViewModel.self) private var playerViewModel
    @Bindable var subtitleViewModel: SubtitleViewModel
    @State private var showSubtitlePanel = false

    var body: some View {
        @Bindable var player = playerViewModel

        VStack(spacing: 12) {
            // Progress bar
            VStack(spacing: 4) {
                let maxTime = safeMaxTime(player.totalTime)
                Slider(
                    value: $player.currentTime,
                    in: 0...maxTime
                ) { editing in
                    if !editing {
                        player.seek(to: player.currentTime)
                    }
                }
                .tint(.orange)
                        .onChange(of: player.volume) { _, v in player.setVolume(v) }

                HStack {
                    Text(formatTime(player.currentTime))
                        .font(.caption2)
                    Spacer()
                    Text(formatTime(player.totalTime))
                        .font(.caption2)
                }
                .foregroundStyle(.secondary)
            }

            // Main controls
            HStack(spacing: 20) {
                Button {
                    player.togglePlayPause()
                } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.title2)
                }
                .buttonStyle(.plain)

                HStack(spacing: 4) {
                    Image(systemName: "speaker.fill")
                        .font(.caption)
                    Slider(value: $player.volume, in: 0...1)
                        .frame(width: 80)
                        .tint(.orange)
                        .onChange(of: player.volume) { _, v in player.setVolume(v) }
                }

                Spacer()

                Picker("倍速", selection: $player.rate) {
                    ForEach(player.availableRates, id: \.self) { rate in
                        Text(String(format: "%.1fx", rate)).tag(rate)
                    }
                }
                .pickerStyle(.menu)
                    .onChange(of: player.rate) { _, r in player.setRate(r) }
                .frame(width: 70)

                Button {
                    showSubtitlePanel = true
                } label: {
                    Image(systemName: "captions.bubble.fill")
                        .font(.title3)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal, 20)
        .padding(.bottom, 20)
        .sheet(isPresented: $showSubtitlePanel) {
            SubtitlePanelView(subtitleViewModel: subtitleViewModel)
        }
    }

    /// Guard against NaN / infinite values that would crash Slider range
    private func safeMaxTime(_ time: Double) -> Double {
        guard time.isFinite, time > 0 else { return 1.0 }
        return max(time, 1.0)
    }

    private func formatTime(_ seconds: Double) -> String {
        guard seconds.isFinite else { return "00:00" }
        let h = Int(seconds) / 3600
        let m = (Int(seconds) % 3600) / 60
        let s = Int(seconds) % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%02d:%02d", m, s)
    }
}
