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
    var totalSitesFound = 0
    var directSitesFound = 0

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
        loadStatus = "连接 \(sourceURL.prefix(40))..."
        defer { isLoading = false }

        do {
            let config = try await parser.parseConfig(from: sourceURL)
            totalSitesFound = config.sites.count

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

            // Only create providers for direct JSON sources (type 0/1/2)
            addProviders(from: config)

            var urls = UserDefaults.standard.stringArray(forKey: userDefaultsKey) ?? []
            if !urls.contains(sourceURL) {
                urls.append(sourceURL)
                UserDefaults.standard.set(urls, forKey: userDefaultsKey)
            }

            loadStatus = "✅ \(providers.count) 个可用源 (共 \(config.sites.count) 站点)"
            isReady = !providers.isEmpty
        } catch {
            errorMessage = error.localizedDescription
            loadStatus = "❌ 源加载失败"
            isReady = false
        }
    }

    private func addProviders(from config: TVBoxConfig) {
        let parserURL = config.parsers.first?.url
        var added = 0

        for siteConfig in config.sites {
            // Only add type 0/1/2 (direct JSON APIs). Skip type 3/4 (JAR).
            guard let typeInt = Int(siteConfig.type), typeInt <= 2 else { continue }

            // Skip if API URL is invalid
            guard !siteConfig.api.isEmpty,
                  siteConfig.api.hasPrefix("http") else { continue }

            let provider = TVBoxSourceProvider(config: siteConfig, parserURL: parserURL)
            if !providers.contains(where: { $0.sourceKey == provider.sourceKey }) {
                providers.append(provider)
                added += 1
            }
        }
        directSitesFound = added
    }

    func removeProvider(key: String) {
        providers.removeAll { $0.sourceKey == key }
        isReady = !providers.isEmpty
    }

    func healthCheck() async {
        loadStatus = "检测源健康状态..."
        for provider in providers {
            provider.isHealthy = await provider.ping()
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
            errorMessage = "无法连接源服务器，请检查网络后重试"
        }
    }
}
