import Foundation
import Observation

@MainActor
@Observable
final class SourceManager {
    var providers: [any ResourceProvider] = []
    var isLoading = false
    var errorMessage: String?
    var loadStatus: String = ""
    var isReady = false

    private let parser = TVBoxConfigParser()
    private let userDefaultsKey = "sourceConfigURLs"

    private let defaultSourceURLs = [
        "https://raw.liucn.cc/box/m.json",
        "https://raw.githubusercontent.com/liu673cn/box/main/m.json"
    ]

    init() {
        Task { await loadSavedSources() }
    }

    func addSource(url sourceURL: String) async {
        isLoading = true
        errorMessage = nil
        loadStatus = "正在连接 \(sourceURL.prefix(40))..."
        defer { isLoading = false }

        do {
            let config = try await parser.parseConfig(from: sourceURL)

            // Save to disk
            let encoder = JSONEncoder()
            encoder.outputFormatting = .prettyPrinted
            let data = try encoder.encode(config)
            let fileName = sourceURL
                .replacingOccurrences(of: "://", with: "_")
                .replacingOccurrences(of: "/", with: "_")
                .appending(".json")
            let dir = URL.appSupportDir.appendingPathComponent("Sources", isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try data.write(to: dir.appendingPathComponent(fileName))

            addProviders(from: config)

            var urls = UserDefaults.standard.stringArray(forKey: userDefaultsKey) ?? []
            if !urls.contains(sourceURL) {
                urls.append(sourceURL)
                UserDefaults.standard.set(urls, forKey: userDefaultsKey)
            }

            loadStatus = "✅ 加载 \(config.sites.count) 个站点"
            isReady = !providers.isEmpty
        } catch {
            errorMessage = "\(error.localizedDescription)"
            loadStatus = "❌ 源加载失败"
        }
    }

    private func addProviders(from config: TVBoxConfig) {
        let parserURL = config.parsers.first?.url
        for siteConfig in config.sites {
            let provider = TVBoxSourceProvider(config: siteConfig, parserURL: parserURL)
            if !providers.contains(where: { $0.sourceKey == provider.sourceKey }) {
                providers.append(provider)
            }
        }
    }

    func removeProvider(key: String) {
        providers.removeAll { $0.sourceKey == key }
        isReady = !providers.isEmpty
    }

    func healthCheck() async {
        loadStatus = "检测源健康状态..."
        for provider in providers {
            let healthy = await provider.ping()
            provider.isHealthy = healthy
        }
        let healthyCount = providers.filter(\.isHealthy).count
        loadStatus = "健康: \(healthyCount)/\(providers.count)"
    }

    private func loadSavedSources() async {
        for url in defaultSourceURLs {
            if providers.isEmpty {
                await addSource(url: url)
                if !providers.isEmpty { break }
            }
        }

        if providers.isEmpty {
            if let bundlePath = Bundle.main.path(forResource: "default_sources", ofType: "json") {
                await addSource(url: bundlePath)
            }
        }

        let urls = UserDefaults.standard.stringArray(forKey: userDefaultsKey) ?? []
        for url in urls where !defaultSourceURLs.contains(url) {
            await addSource(url: url)
        }

        isReady = !providers.isEmpty
        if !isReady && errorMessage == nil {
            errorMessage = "无法连接源服务器，请检查网络"
        }
    }
}
