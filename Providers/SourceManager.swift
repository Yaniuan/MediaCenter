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
    private let defaultSourceURL = AppConstants.defaultSourceURL

    init() {
        Task { await loadSavedSources() }
    }

    func addSource(url sourceURL: String) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let config = try await parser.parseConfig(from: sourceURL)
            let encoder = JSONEncoder()
            encoder.outputFormatting = .prettyPrinted
            let data = try encoder.encode(config)
            let fileName = sourceURL
                .replacingOccurrences(of: "://", with: "_")
                .replacingOccurrences(of: "/", with: "_")
                .appending(".json")
            let fileURL = URL.appSupportDir
                .appendingPathComponent("Sources", isDirectory: true)
                .appendingPathComponent(fileName)
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(),
                                                     withIntermediateDirectories: true)
            try data.write(to: fileURL)

            let parserURL = config.parsers.first?.url
            for siteConfig in config.sites {
                let provider = TVBoxSourceProvider(config: siteConfig, parserURL: parserURL)
                if !providers.contains(where: { $0.sourceKey == provider.sourceKey }) {
                    providers.append(provider)
                }
            }

            var urls = UserDefaults.standard.stringArray(forKey: userDefaultsKey) ?? []
            if !urls.contains(sourceURL) {
                urls.append(sourceURL)
                UserDefaults.standard.set(urls, forKey: userDefaultsKey)
            }
        } catch {
            errorMessage = "加载源失败: \(error.localizedDescription)"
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
        let urls = UserDefaults.standard.stringArray(forKey: userDefaultsKey) ?? [defaultSourceURL]
        for url in urls {
            await addSource(url: url)
        }
    }
}
