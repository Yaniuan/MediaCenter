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

    /// Working TVBox multi-repo config URLs - loaded in parallel and merged
    private let defaultSourceURLs = [
        // liucn main box (228 sites, ~14 direct API providers)
        "https://raw.liucn.cc/box/m.json",
        // dxawi collection
        "https://dxawi.github.io/0/0.json",
        // yw88075 collection (large, has JSON quirks handled by sanitizer)
        "https://raw.githubusercontent.com/yw88075/tvbox/main/dr/js.json",
        // FongMi CatVodSpider
        "https://raw.githubusercontent.com/FongMi/CatVodSpider/main/json/config.json",
        "https://gitlab.com/duomv/dzhipy/-/raw/main/index.json",
        "https://jihulab.com/xuanzhuapp/xzys/-/raw/main/xzvip.json",
        "https://download.kstore.space/download/2883/nzk/nzk0722.json",
        "https://git.acwing.com/iduoduo/orange/-/raw/main/jsm.json",
        "https://youdu.fan/DC.txt",
        "https://qixing.myhkw.com/DC.txt",
        "https://api.hgyx.vip/hgyx.json",
        "https://9xi4o.tk/tvbox.json",
        "https://ghproxy.net/https://raw.githubusercontent.com/yyfxz/qqtv/main/qq.json",
        "https://ghproxy.net/https://raw.githubusercontent.com/xiaolinshao/linshao/main/1.json",
        "https://mirror.ghproxy.com/https://raw.githubusercontent.com/supermeguo/BoxRes/main/Myuse/cat.json",
        "https://mirror.ghproxy.com/https://raw.githubusercontent.com/kunkka1986/my.img/main/frjbox.json",
    ]

    init() {
        AppLogger.clear()
        AppLogger.log("SourceManager init")
        Task { await loadSavedSources() }
    }

    func addSource(url sourceURL: String) async {
        isLoading = true; errorMessage = nil
        loadStatus = "连接 \(sourceURL.prefix(40))..."
        AppLogger.log("SourceManager.addSource: \(sourceURL)")
        defer { isLoading = false }

        do {
            let config = try await parser.parseConfig(from: sourceURL)
            let before = providers.count
            addProviders(from: config)
            let added = providers.count - before
            totalSitesFound += config.sites.count
            AppLogger.log("Parsed \(config.sites.count) sites, added \(added) new (total: \(providers.count))")

            // Persist config
            let encoder = JSONEncoder()
            encoder.outputFormatting = .prettyPrinted
            if let data = try? encoder.encode(config) {
                let fileName = sourceURL
                    .replacingOccurrences(of: "://", with: "_")
                    .replacingOccurrences(of: "/", with: "_")
                    .appending(".json")
                let dir = URL.appSupportDir.appendingPathComponent("Sources", isDirectory: true)
                try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                try? data.write(to: dir.appendingPathComponent(fileName))
            }

            var urls = UserDefaults.standard.stringArray(forKey: userDefaultsKey) ?? []
            if !urls.contains(sourceURL) { urls.append(sourceURL); UserDefaults.standard.set(urls, forKey: userDefaultsKey) }

            loadStatus = added > 0 ? "✅ +\(added)" : "⏭️"
            isReady = !providers.isEmpty
        } catch {
            loadStatus = "❌"
            AppLogger.log("SourceManager ERROR (\(sourceURL.prefix(50))): \(error.localizedDescription)")
        }
    }

    /// Collects working parser URLs from all configs
    private var globalParserURL: String?

    private func addProviders(from config: TVBoxConfig) {
        // Find first parser with a real HTTP URL
        let configParserURL = config.parsers.first(where: { p in
            (p.url.hasPrefix("http://") || p.url.hasPrefix("https://")) && p.url.count > 15
        })?.url

        // Save as global parser URL if we find a better one
        if let pu = configParserURL, !pu.isEmpty {
            globalParserURL = pu
        }

        // Use the best available parser: config-specific first, then global
        let parserURL = configParserURL ?? globalParserURL
        var added = 0; var skipped = 0; var badType = 0; var badURL = 0

        for siteConfig in config.sites {
            guard let typeInt = Int(siteConfig.type) else {
                badType += 1; continue
            }
            guard typeInt <= 2 else { skipped += 1; continue }
            guard !siteConfig.api.isEmpty, siteConfig.api.hasPrefix("http") else {
                badURL += 1; continue
            }

            let provider = TVBoxSourceProvider(config: siteConfig, parserURL: parserURL)
            if !providers.contains(where: { $0.sourceKey == provider.sourceKey }) {
                providers.append(provider)
                added += 1
            }
        }
        directSitesFound += added
        AppLogger.log("addProviders: +\(added) skip=\(skipped) badType=\(badType) badURL=\(badURL)")
    }

    func removeProvider(key: String) {
        providers.removeAll { $0.sourceKey == key }
        isReady = !providers.isEmpty
    }

    func healthCheck() async {
        loadStatus = "检测中..."
        for provider in providers {
            provider.isHealthy = await provider.ping()
        }
        let h = providers.filter(\.isHealthy).count
        loadStatus = "健康: \(h)/\(providers.count)"
    }

    /// Load ALL configs IN PARALLEL, merge providers
    private func loadSavedSources() async {
        var allURLs = defaultSourceURLs
        let saved = UserDefaults.standard.stringArray(forKey: userDefaultsKey) ?? []
        for url in saved where !allURLs.contains(url) {
            allURLs.append(url)
        }

        AppLogger.log("loadSavedSources: \(allURLs.count) urls to try")

        // Load all configs in parallel via task group
        await withTaskGroup(of: (String, TVBoxConfig?).self) { group in
            for url in allURLs {
                let u = url
                group.addTask { [parser] in
                    do {
                        let config = try await parser.parseConfig(from: u)
                        return (u, config)
                    } catch {
                        AppLogger.log("Config fail \(u.prefix(40)): \(error.localizedDescription)")
                        return (u, nil)
                    }
                }
            }

            for await (url, config) in group {
                guard let config = config else { continue }
                let before = providers.count
                addProviders(from: config)
                let added = providers.count - before
                AppLogger.log("Merged \(url.prefix(45)): +\(added) (total:\(providers.count))")

                if let data = try? JSONEncoder().encode(config) {
                    let fileName = url
                        .replacingOccurrences(of: "://", with: "_")
                        .replacingOccurrences(of: "/", with: "_")
                        .appending(".json")
                    let dir = URL.appSupportDir.appendingPathComponent("Sources", isDirectory: true)
                    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                    try? data.write(to: dir.appendingPathComponent(fileName))
                }
            }
        }
        // Assign global parser URL to providers that don't have one
        if let globalParser = globalParserURL {
            AppLogger.log("Global parser URL: \(globalParser.prefix(80))")
            for i in 0..<providers.count {
                if providers[i].parserURL == nil || providers[i].parserURL?.isEmpty == true {
                    providers[i].parserURL = globalParser
                }
            }
            AppLogger.log("Assigned global parser to providers, each now has parserURL")
        } else {
            AppLogger.log("WARNING: No global parser URL found! Providers will use direct URLs.")
        }
        isReady = !providers.isEmpty
        loadStatus = isReady ? "✅ \(providers.count) 源" : "无可用源"
        AppLogger.log("loadSavedSources done: ready=\(isReady) providers=\(providers.count)")
    }
}
