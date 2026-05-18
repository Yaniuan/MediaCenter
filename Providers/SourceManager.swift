import Foundation
import Observation

@MainActor
@Observable
final class SourceManager {
    var providers: [any ResourceProvider] = []
    var isLoading = false
    var errorMessage: String?

    private let parser = TVBoxConfigParser()
    private let userDefaultsKey = "sourceConfigURLs"

    // Default sources (tried in order)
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

            // Create providers
            addProviders(from: config)

            // Save URL
            var urls = UserDefaults.standard.stringArray(forKey: userDefaultsKey) ?? []
            if !urls.contains(sourceURL) {
                urls.append(sourceURL)
                UserDefaults.standard.set(urls, forKey: userDefaultsKey)
            }
        } catch {
            errorMessage = "加载源失败: \(error.localizedDescription)"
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
        for provider in providers {
            let healthy = await provider.ping()
            provider.isHealthy = healthy
        }
    }

    private func loadSavedSources() async {
        // Try each default source URL until one works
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

        // Also try bundled local fallback
        if !loaded {
            if let bundlePath = Bundle.main.path(forResource: "default_sources", ofType: "json") {
                await addSource(url: bundlePath)
            }
        }

        // Load any user-added URLs
        let urls = UserDefaults.standard.stringArray(forKey: userDefaultsKey) ?? []
        for url in urls {
            if !defaultSourceURLs.contains(url) {
                await addSource(url: url)
            }
        }
    }
}
