import SwiftUI

/// Renders subtitle text on top of the video player based on current playback time
struct SubtitleOverlayView: View {
    @Bindable var viewModel: SubtitleViewModel
    let currentTime: Double

    var body: some View {
        GeometryReader { geo in
            if viewModel.isEnabled, let cue = viewModel.currentCue {
                VStack {
                    switch viewModel.position {
                    case .top:
                        Spacer(minLength: 40)
                        subtitleText(cue.text)
                        Spacer()
                    case .middle:
                        Spacer()
                        subtitleText(cue.text)
                        Spacer()
                    case .bottom:
                        Spacer()
                        subtitleText(cue.text)
                        Spacer(minLength: 60)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onChange(of: currentTime) { _, time in
            viewModel.updateCurrentTime(time)
        }
    }

    @ViewBuilder
    private func subtitleText(_ text: String) -> some View {
        Text(text)
            .font(.system(size: viewModel.fontSize, weight: .medium))
            .foregroundColor(.white)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color.black.opacity(0.6))
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .padding(.horizontal, 40)
            .shadow(color: .black.opacity(0.5), radius: 4)
    }
}
