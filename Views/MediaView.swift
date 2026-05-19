import SwiftUI
import WebKit

struct MediaView: View {
    @State private var selectedPlatform: MediaPlatform = .douyin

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

            // Web content
            WebView(url: selectedPlatform.url)
                .edgesIgnoringSafeArea(.bottom)
        }
        .navigationTitle("媒体")
    }
}

// MARK: - Platforms

enum MediaPlatform: CaseIterable {
    case douyin
    case huya
    case douyu
    case bilibili
    case wb

    var name: String {
        switch self {
        case .douyin: "抖音"
        case .huya: "虎牙"
        case .douyu: "斗鱼"
        case .bilibili: "B站"
        case .wb: "微博"
        }
    }

    var icon: String {
        switch self {
        case .douyin: "music.note"
        case .huya: "gamecontroller"
        case .douyu: "fish"
        case .bilibili: "tv"
        case .wb: "bubble.right"
        }
    }

    var url: URL {
        switch self {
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
