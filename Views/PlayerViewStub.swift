#if !canImport(VLCKit)

import SwiftUI

/// Fallback player view when VLCKit is not available
struct PlayerView: View {
    @Environment(PlayerViewModel.self) private var viewModel
    @State private var subtitleViewModel = SubtitleViewModel()

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "play.rectangle.fill")
                .font(.system(size: 60))
                .foregroundStyle(.orange)

            Text("VLCKit 未安装")
                .font(.title2)
                .fontWeight(.bold)

            Text("请按照以下步骤安装 VLCKit：\n1. 从 https://github.com/videolan/vlckit-spm 下载\n2. 在 Xcode 中添加 VLCKit 依赖\n3. 重新编译项目")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)

            if let url = viewModel.playUrl {
                Text("播放地址: \(url)")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
    }
}

#endif
