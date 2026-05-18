import Foundation
import Observation

@MainActor
@Observable
final class SourceManager {
    var providers: [any ResourceProvider] = []
    var isLoading = false
    var errorMessage: String?
    var loadStatus: String = ""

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
        loadStatus = "正在加载 \(sourceURL.prefix(50))..."
        defer { isLoading = false }

        do {
            let config = try await parser.parseConfig(from: sourceURL)

            // Save config to disk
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

            loadStatus = "✅ 加载完成: \(config.sites.count) 个站点"
        } catch {
            errorMessage = "加载源失败: \(error.localizedDescription)"
            loadStatus = "❌ \(errorMessage ?? "")"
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
    }

    func healthCheck() async {
        loadStatus = "正在检测源健康状态..."
        for provider in providers {
            let healthy = await provider.ping()
            provider.isHealthy = healthy
        }
        let healthy = providers.filter(\.isHealthy).count
        loadStatus = "健康: \(healthy)/\(providers.count)"
    }

    private func loadSavedSources() async {
        var loaded = false

        for url in defaultSourceURLs {
            if !loaded {
                await addSource(url: url)
                if !providers.isEmpty {
                    loaded = true
                    break
                }
            }
        }

        if !loaded {
            if let bundlePath = Bundle.main.path(forResource: "default_sources", ofType: "json") {
                await addSource(url: bundlePath)
            }
        }

        let urls = UserDefaults.standard.stringArray(forKey: userDefaultsKey) ?? []
        for url in urls {
            if !defaultSourceURLs.contains(url) {
                await addSource(url: url)
            }
        }
    }
}
