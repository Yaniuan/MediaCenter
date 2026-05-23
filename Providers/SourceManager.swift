import Foundation
import CryptoKit
import Observation

struct UnavailableProviderSummary: Identifiable, Hashable {
    let id: String
    let name: String
    let baseURL: String
    let reason: String
    let parserURL: String?
    let origin: String
}

@MainActor
@Observable
final class SourceManager {
    var providers: [any ResourceProvider] = []
    var unavailableProviders: [UnavailableProviderSummary] = []
    /// Track source origin: sourceKey -> "remote" (GitHub) or "local" (TVBox config)
    var providerOrigins: [String: String] = [:]
    var isLoading = false
    var isValidatingProviders = false
    var errorMessage: String?
    var loadStatus: String = ""
    var isReady = false
    var totalSitesFound = 0
    var directSitesFound = 0

    /// Remote source passport protection
    var isRemoteUnlocked = false
    private let passportDefaultsKey = "remotePassportHash"
    private let remoteUnlockedKey = "remoteUnlocked"
    private let sourceValidationCacheKey = "sourceValidationCache"
    nonisolated private static let validationKeywords = ["斗罗大陆", "流浪地球", "庆余年"]

    private func stableHash(_ s: String) -> String {
        let data = Data(s.utf8)
        let digest = SHA256.hash(data: data)
        return digest.compactMap { String(format: "%02x", $0) }.joined()
    }

    private let parser = TVBoxConfigParser()
    private let userDefaultsKey = "sourceConfigURLs"

    /// Working TVBox multi-repo config URLs - loaded in parallel and merged
    private let defaultSourceURLs = [
        // === 刘备 main box (228 sites, ~14 direct API providers) ===
        "https://raw.liucn.cc/box/m.json",
        // === dxawi collection ===
        "https://dxawi.github.io/0/0.json",
        // === yw88075 collection ===
        "https://raw.githubusercontent.com/yw88075/tvbox/main/dr/js.json",
        // === FongMi CatVodSpider ===
        "https://raw.githubusercontent.com/FongMi/CatVodSpider/main/json/config.json",
        // === 道长 ===
        "https://gitlab.com/duomv/dzhipy/-/raw/main/index.json",
        // === 炫猪 ===
        "https://jihulab.com/xuanzhuapp/xzys/-/raw/main/xzvip.json",
        // === 潇洒空间 / D佬魔改 ===
        "https://download.kstore.space/download/2883/nzk/nzk0722.json",
        // === PG线路 ===
        "https://git.acwing.com/iduoduo/orange/-/raw/main/jsm.json",
        // === HG线路 ===
        "https://api.hgyx.vip/hgyx.json",
        // === 盐枭 ===
        "https://9xi4o.tk/tvbox.json",
        // === 小林 ===
        "https://ghproxy.net/https://raw.githubusercontent.com/xiaolinshao/linshao/main/1.json",
        // === 柠檬 ===
        "https://mirror.ghproxy.com/https://raw.githubusercontent.com/supermeguo/BoxRes/main/Myuse/cat.json",
        // === 缝纫机 ===
        "https://mirror.ghproxy.com/https://raw.githubusercontent.com/kunkka1986/my.img/main/frjbox.json",

        // === 饭太硬 ===
        "http://www.饭太硬.com/tv",
        "http://fty.888484.xyz/tv",
        "http://fty.xxooo.cf/tv",
        // === 肥猫 ===
        "http://肥猫.com/",
        // === 摸鱼4K ===
        "http://我不是.摸鱼儿.top",
        // === 毒盒 ===
        "https://毒盒.com/tv",
        "https://tv.youdu.fan:666/毒盒影视/",
        // === OK线路 ===
        "http://ok321.top/ok",
        // === 聚玩盒子 ===
        "http://xhztv.top/xhz",
        "http://xhztv.top/4k.json",
        // === 盒子迷 ===
        "https://盒子迷.top/禁止贩卖",
        // === 云星日记 ===
        "http://itvbox.cc/云星日记",
        // === 欧歌 ===
        "http://tv.nxog.top/m/",
        // === 爱尚（春盈天下） ===
        "https://gitlink.org.cn/api/hailin/aishangtv5/raw/tvbox/aishang.json?ref=master",
        // === 宝盒没宝 ===
        "https://gh.con.sh/https://raw.githubusercontent.com/guot55/yg/main/ygbox.json",
        // === 王小二放牛娃 ===
        "http://tvbox.王二小放牛娃.top",
        "http://tvbox.王二小放牛娃.xyz",
        // === 喵影视 ===
        "http://meowtv.top/tv",
        // === 巧记 ===
        "http://cdn.qiaoji8.com/tvbox.json",
        "http://pandown.pro/tvbox/tvbox.json",
        // === 香雅情 ===
        "https://github.moeyy.xyz/https://raw.githubusercontent.com/xyq254245/xyqonlinerule/main/XYQTVBox.json",
        // === 南风 ===
        "https://github.moeyy.xyz/https://raw.githubusercontent.com/yoursmile66/TVBox/main/XC.json",
        // === 环宇轩 ===
        "https://gitee.com/hyxuan_admin/xnf/raw/master/xnfx.json",
        // === 龙伊 ===
        "https://龙伊.top",
        // === 无界 ===
        "https://www.无界.top/无界线路禁止贩卖",
        // === 骚零（Ray） ===
        "https://100km.top/0",
        // === 天天开心 ===
        "http://ttkx.live:55/天天开心",
        // === 电视盒子集 ===
        "https://chuanshuo.77blog.cn/dc.json",
        // === 挺好分享 ===
        "http://ztha.top/TVBox/thdjk.json",
        // === 六王爷 ===
        "http://www.0746lhl.top/box/lwytv.json",
        // === 雷蒙影视 ===
        "https://gh.con.sh/https://raw.githubusercontent.com/n3rddd/N3RD/master/JN/%E9%9B%B7%E8%92%99%E5%BD%B1%E8%A7%86.bmp",
        // === 码点小干货 ===
        "http://120.79.4.185/dc.json",
        // === 夜猫子 ===
        "https://jihulab.com/ymz1231/xymz/-/raw/main/ymz",
        // === 小马影视 ===
        "https://szyyds.cn/tv/x.json",
        // === 一十线路 ===
        "http://jin.锦哥哥.love",
        // === 欧歌 多仓/备用 ===
        "http://tv.nxog.top",
        "http://tv.nxog.top/api.php?mz=xb&id=1&b=欧歌",
        "http://m.nxog.top/nxog/ou1.php?url=http://tv.nxog.top&b=欧歌",
        "http://vip.nxog.top/",
        "http://tv.nxog.top/api.php?mz=xb&id=1&b=白嫖小蚂蚁",
        // === 毒盒 多线路 ===
        "https://tv.youdu.fan:666",
        // === 恒星育华学堂 ===
        "http://恒星.net/ZC.json",
        // === 全网影视 ===
        "http://ww.weidonglong.com/ysc50311.json",
        // === 天微科技 ===
        "http://tvkj.top/DC.txt",
        // === 小盒子 ===
        "http://xhztv.top/tvbox.txt",
        "http://xhztv.top/DC.txt",
        "http://xhztv.top/dc",
        // === 摸鱼多线路 ===
        "http://小鱼干.摸鱼儿.top",
        // === 西夏影视 ===
        "https://d.kstore.space/download/2912/xx888.json",
        // === 无邪优选仓 ===
        "https://www.gitlink.org.cn/api/wxrj/wx/raw/wx.json?ref=master",
        // === 宝盒视界 ===
        "https://gh.con.sh/https://raw.githubusercontent.com/guot55/yg/main/dc2.json",
        // === 挺好分享多线路 ===
        "http://ztha.top/TVBox/FLCK.json",
        // === 可视仓库 ===
        "http://itvbox.cc/可视仓库",
        // === qq json ===
        "https://ghproxy.net/https://raw.githubusercontent.com/yyfxz/qqtv/main/qq.json",
        // === 肥猫备用 ===
        "https://like.肥猫.com/PandaQ",
        "http://肥猫.live/",
        "http://小白.love",
        "http://我不是.肥猫.live/",
        // === 欧歌备用（URL参数带中文） ===
        "http://xn--218-mf3g9f.v.nxog.top/m/111.php?ou=公众号欧歌app&mz=index&jar=index&123&b=欧歌218",
        "http://xn--8lo-mf3g9f.v.nxog.top/m/111.php?ou=公众号欧歌app&mz=index&jar=index&123&b=欧歌8lo",
        // === 王小二放牛娃 备用 ===
        "http://tvbox.xn--4kq62z5rby2qupq9ub.xyz/",
        // === 肥猫软件 ===
        "https://mp-064c2f8f-83e1-4bd3-a4a5-103f278b40df.cdn.bspapp.com/cloudstorage/bd112246-eb72-4aeb-8566-c80aafcd42a7.bmp",
        // === 霜辉月明py ===
        "https://999740.xyz/raw.githubusercontent.com/lm317379829/PyramidStore/pyramid/py.json",
        // === okjack ===
        "https://jihulab.com/okcaptain/kko/raw/main/ok.txt",
        // === 其他 ===
        "https://youdu.fan/DC.txt",
        "https://qixing.myhkw.com/DC.txt",

        // === 影探线路 ===
        "http://www.lyyytv.cn/yt/yt.json",
        // === 无意线路 ===
        "https://www.wya6.cn/tv/yc.json",
        // === 健康家用 ===
        "https://gitlab.com/noimank/tvbox/-/raw/main/tvbox1.json",
        // === 高天流云系列 ===
        "https://gh-proxy.com/raw.githubusercontent.com/gaotianliuyun/gao/master/0827.json",
        "https://gh-proxy.com/raw.githubusercontent.com/gaotianliuyun/gao/master/js.json",
        "https://gh-proxy.com/raw.githubusercontent.com/gaotianliuyun/gao/master/XYQ.json",

        // === 聚玩盒子新增 ===
        "http://box.ufuzi.com/tv/qq/短剧频道/api.json",
        "http://fmys.top/fmys.json",
        "http://hello.肥猫.com",
        "http://qxyc.cc/自用测试",
        "http://我不是.摸鱼儿.com",
        "https://3043.kstore.space/bhvip/bh/bh2.json",
        "https://3043.kstore.space/bhvip/bh/box.json",
        "https://7337.kstore.vip/tw.json",
        "https://9280.kstore.space/wex.json",
        "https://chuanshuo.77blog.cn/tv.json",
        "https://jihulab.com/ymz1231/xymz/-/raw/main/ymshaoer",
        "https://ym.wya6.cn/",
        "https://yydsys.top/duo",
    ]

    // MARK: - Provider Cache

    private struct CachedEntry: Codable {
        let sourceKey: String
        let sourceName: String
        let baseURL: String
        let sourceType: String
        let providerKind: String?
        let searchURLTemplate: String?
        var parserURL: String?
        var origin: String
    }

    private struct SourceValidationRecord: Codable {
        let available: Bool
        let checkedAt: Date
        let reason: String?
    }

    private struct ValidationOutcome {
        let index: Int
        let provider: any ResourceProvider
        let isAvailable: Bool
        let reason: String
    }

    private var cacheFileURL: URL {
        URL.appSupportDir
            .appendingPathComponent("Sources", isDirectory: true)
            .appendingPathComponent("provider_cache.json")
    }

    private func saveProviderCache() {
        let entries: [CachedEntry] = providers.compactMap { p in
            let origin = providerOrigins[p.sourceKey] ?? "local"
            let type = p.sourceType == .direct ? "0" : "3"
            let providerKind: String
            let searchURLTemplate: String?

            if let provider = p as? FQDMHTMLProvider {
                providerKind = "fqdm_html"
                searchURLTemplate = nil
                _ = provider
            } else if let provider = p as? SimpleRemoteProvider {
                providerKind = "simple_remote"
                searchURLTemplate = provider.searchURLTemplate
            } else {
                providerKind = "tvbox"
                searchURLTemplate = nil
            }

            return CachedEntry(
                sourceKey: p.sourceKey,
                sourceName: p.sourceName,
                baseURL: p.baseURL,
                sourceType: type,
                providerKind: providerKind,
                searchURLTemplate: searchURLTemplate,
                parserURL: p.parserURL,
                origin: origin
            )
        }
        guard !entries.isEmpty else { return }
        do {
            try FileManager.default.createDirectory(at: cacheFileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(entries)
            try data.write(to: cacheFileURL)
            AppLogger.log("Saved \(entries.count) providers to cache")
        } catch {
            AppLogger.log("Cache save failed: \(error.localizedDescription)")
        }
    }

    @discardableResult
    private func loadProviderCache() -> Bool {
        guard let data = try? Data(contentsOf: cacheFileURL),
              let entries = try? JSONDecoder().decode([CachedEntry].self, from: data),
              !entries.isEmpty else { return false }

        providers.removeAll()
        unavailableProviders.removeAll()
        providerOrigins.removeAll()

        for e in entries {
            let providerKind = e.providerKind ?? "tvbox"
            let provider: any ResourceProvider

            switch providerKind {
            case "fqdm_html":
                provider = FQDMHTMLProvider()
            case "simple_remote":
                provider = SimpleRemoteProvider(
                    key: e.sourceKey,
                    name: e.sourceName,
                    apiURL: e.baseURL,
                    searchURL: e.searchURLTemplate ?? "\(e.baseURL)?wd={keyword}"
                )
            default:
                let config = SourceConfig(
                    key: e.sourceKey,
                    name: e.sourceName,
                    type: e.sourceType,
                    api: e.baseURL,
                    searchable: nil,
                    quickSearch: nil,
                    jar: nil,
                    ext: nil,
                    categories: nil
                )
                provider = TVBoxSourceProvider(config: config, parserURL: e.parserURL)
            }

            provider.parserURL = e.parserURL
            providers.append(provider)
            providerOrigins[e.sourceKey] = e.origin
        }

        registerBuiltInProviders()
        applyCachedValidationRecords()

        AppLogger.log("Loaded \(providers.count) providers from cache")
        return true
    }

    private func registerBuiltInProviders() {
        guard !providers.contains(where: { $0.sourceKey == "fqdm_public" }) else { return }
        providers.append(FQDMHTMLProvider())
        providerOrigins["fqdm_public"] = "local"
        AppLogger.log("Registered built-in provider: fqdm_public")
    }

    private func loadValidationCache() -> [String: SourceValidationRecord] {
        guard let data = UserDefaults.standard.data(forKey: sourceValidationCacheKey),
              let records = try? JSONDecoder().decode([String: SourceValidationRecord].self, from: data) else {
            return [:]
        }
        return records
    }

    private func saveValidationCache(_ records: [String: SourceValidationRecord]) {
        guard let data = try? JSONEncoder().encode(records) else { return }
        UserDefaults.standard.set(data, forKey: sourceValidationCacheKey)
    }

    private func appendUnavailableSummary(for provider: any ResourceProvider, reason: String) {
        let key = provider.sourceKey.isEmpty ? "\(provider.sourceName)|\(provider.baseURL)" : provider.sourceKey
        let summary = UnavailableProviderSummary(
            id: key,
            name: provider.sourceName,
            baseURL: provider.baseURL,
            reason: reason,
            parserURL: provider.parserURL,
            origin: providerOrigins[provider.sourceKey] ?? "local"
        )
        if !unavailableProviders.contains(summary) {
            unavailableProviders.append(summary)
        }
    }

    private func applyCachedValidationRecords() {
        let cache = loadValidationCache()
        guard !cache.isEmpty else { return }

        let cutoff = Date().addingTimeInterval(-24 * 60 * 60)
        var kept: [any ResourceProvider] = []
        var hidden: [UnavailableProviderSummary] = []

        for provider in providers {
            guard let record = cache[provider.sourceKey], record.checkedAt >= cutoff else {
                kept.append(provider)
                continue
            }

            if record.available {
                kept.append(provider)
            } else {
                let summary = UnavailableProviderSummary(
                    id: provider.sourceKey.isEmpty ? "\(provider.sourceName)|\(provider.baseURL)" : provider.sourceKey,
                    name: provider.sourceName,
                    baseURL: provider.baseURL,
                    reason: record.reason ?? "最近一次验证未通过",
                    parserURL: provider.parserURL,
                    origin: providerOrigins[provider.sourceKey] ?? "local"
                )
                hidden.append(summary)
            }
        }

        providers = kept
        unavailableProviders = hidden.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    func findProvider(by key: String, includeUnavailable: Bool = true) -> (any ResourceProvider)? {
        if let active = providers.find(by: key) {
            return active
        }
        guard includeUnavailable,
              let data = try? Data(contentsOf: cacheFileURL),
              let entries = try? JSONDecoder().decode([CachedEntry].self, from: data),
              let match = entries.first(where: { $0.sourceKey == key }) else {
            return nil
        }

        switch match.providerKind ?? "tvbox" {
        case "fqdm_html":
            return FQDMHTMLProvider()
        case "simple_remote":
            let provider = SimpleRemoteProvider(
                key: match.sourceKey,
                name: match.sourceName,
                apiURL: match.baseURL,
                searchURL: match.searchURLTemplate ?? "\(match.baseURL)?wd={keyword}"
            )
            provider.parserURL = match.parserURL
            return provider
        default:
            let config = SourceConfig(
                key: match.sourceKey,
                name: match.sourceName,
                type: match.sourceType,
                api: match.baseURL,
                searchable: nil,
                quickSearch: nil,
                jar: nil,
                ext: nil,
                categories: nil
            )
            let provider = TVBoxSourceProvider(config: config, parserURL: match.parserURL)
            provider.parserURL = match.parserURL
            return provider
        }
    }

    private nonisolated static func validate(provider: any ResourceProvider) async -> (Bool, String) {
        let sourceKey = provider.sourceKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if sourceKey.isEmpty {
            return (false, "缺少 sourceKey")
        }

        if let sampleItem = await preferredSampleItem(for: provider) {
            do {
                let detail = try await provider.getDetail(id: sampleItem.id)
                let episodes = !detail.sources.isEmpty ? detail.sources.flatMap(\.episodes) : detail.episodes
                guard let firstEpisode = episodes.first else {
                    return (false, "详情无可播剧集")
                }

                let resolved = try await provider.getPlayUrl(episode: firstEpisode).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !resolved.isEmpty else {
                    return (false, "播放地址为空")
                }
                guard let url = URL(string: resolved) else {
                    return (false, "播放地址无效")
                }
                guard let contentType = await NetworkService.shared.probeContentType(for: url) else {
                    return (false, "播放目标不可访问")
                }
                if contentType.contains("text/html")
                    || contentType.contains("application/xhtml+xml")
                    || contentType.contains("application/vnd.apple.mpegurl")
                    || contentType.contains("application/x-mpegurl")
                    || contentType.contains("video/")
                    || contentType.contains("audio/") {
                    return (true, "验证通过")
                }
                return (true, "已返回可访问播放目标")
            } catch {
                return (false, "详情/播放解析失败: \(error.localizedDescription)")
            }
        }

        return (false, "首页和搜索都未拿到样本")
    }

    private nonisolated static func preferredSampleItem(for provider: any ResourceProvider) async -> MediaItem? {
        if let homeItem = await sampleItemFromHome(provider) {
            return homeItem
        }
        for keyword in validationKeywords {
            if let searchItem = await sampleItemFromSearch(provider, keyword: keyword) {
                return searchItem
            }
        }
        return nil
    }

    private nonisolated static func sampleItemFromHome(_ provider: any ResourceProvider) async -> MediaItem? {
        do {
            let categories = try await provider.getHomeData()
            return categories.lazy.flatMap(\.items).first
        } catch {
            return nil
        }
    }

    private nonisolated static func sampleItemFromSearch(_ provider: any ResourceProvider, keyword: String) async -> MediaItem? {
        do {
            let results = try await provider.search(keyword: keyword, page: 1)
            return results.first
        } catch {
            return nil
        }
    }

    private func pruneUnavailableProviders() async {
        guard !providers.isEmpty else { return }

        isValidatingProviders = true
        let current = providers
        var validationCache = loadValidationCache()
        unavailableProviders.removeAll()

        let previousStatus = loadStatus
        loadStatus = "验证数据源..."

        var outcomes: [ValidationOutcome] = []
        await withTaskGroup(of: ValidationOutcome.self) { group in
            for (index, provider) in current.enumerated() {
                group.addTask {
                    let (isAvailable, reason) = await Self.validate(provider: provider)
                    return ValidationOutcome(index: index, provider: provider, isAvailable: isAvailable, reason: reason)
                }
            }
            for await outcome in group {
                outcomes.append(outcome)
            }
        }

        outcomes.sort { $0.index < $1.index }

        providers.removeAll()
        for outcome in outcomes {
            validationCache[outcome.provider.sourceKey] = SourceValidationRecord(
                available: outcome.isAvailable,
                checkedAt: Date(),
                reason: outcome.reason
            )
            if outcome.isAvailable {
                providers.append(outcome.provider)
            } else {
                appendUnavailableSummary(for: outcome.provider, reason: outcome.reason)
            }
        }

        unavailableProviders.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        isValidatingProviders = false
        isReady = !providers.isEmpty
        loadStatus = providers.isEmpty
            ? "无已验证可用源"
            : "✅ \(providers.count) 源可用，已隐藏 \(unavailableProviders.count) 个"
        if providers.isEmpty {
            errorMessage = "没有通过验证的可用源"
        } else if errorMessage == nil || errorMessage?.isEmpty == true {
            errorMessage = nil
        }
        AppLogger.log("Source validation finished: active=\(providers.count) hidden=\(unavailableProviders.count) previousStatus=\(previousStatus)")
        saveValidationCache(validationCache)
    }



    init() {
        AppLogger.clear()
        AppLogger.log("SourceManager init")
        
        // Fast path: restore from cache
        if loadProviderCache() {
            isReady = true
            loadStatus = "\(providers.count) 个源（缓存）"
            AppLogger.log("SourceManager: restored \(providers.count) providers from cache")
            
            // Background refresh
            Task.detached { [weak self] in
                guard let self else { return }
                await self.loadSavedSources()
            }
        } else {
            // First launch: full load (local only until passport verified)
            Task { await self.loadSavedSources() }
        }

        // Auto-verify passport in background if previously saved
        if UserDefaults.standard.bool(forKey: remoteUnlockedKey) || UserDefaults.standard.string(forKey: passportDefaultsKey) != nil {
            Task.detached { [weak self] in
                guard let self else { return }
                await self.autoVerifyPassport()
                await self.reloadAllSources()
            }
        }
    }

    func addSource(url sourceURL: String) async {
        isLoading = true; errorMessage = nil
        loadStatus = "连接 \(sourceURL.prefix(40))..."
        AppLogger.log("SourceManager.addSource: \(sourceURL)")
        defer {
            isLoading = false
            saveProviderCache()
        }

        // 1. Try TVBox config parser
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
            await pruneUnavailableProviders()
            return
        } catch {
            AppLogger.log("TVBox parser failed, trying as direct API: \(error.localizedDescription)")
        }

        // 2. Fallback: treat as direct HTTP API source
        let key = sourceURL
            .replacingOccurrences(of: "https://", with: "")
            .replacingOccurrences(of: "http://", with: "")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ".", with: "_")
            .prefix(30)
        let keyStr = String(key)

        guard !providers.contains(where: { $0.sourceKey == keyStr }) else {
            loadStatus = "⏭️"
            return
        }

        // Build search URL from the base API URL
        let baseURL = sourceURL.hasSuffix("/") ? String(sourceURL.dropLast()) : sourceURL
        var searchURL: String
        if sourceURL.contains("{keyword}") || sourceURL.contains("?wd=") {
            searchURL = sourceURL
                .replacingOccurrences(of: "?wd={keyword}", with: "")
                .replacingOccurrences(of: "{keyword}", with: "")
            if !searchURL.contains("?wd=") {
                searchURL = searchURL + "?wd={keyword}"
            }
        } else {
            searchURL = baseURL + "?wd={keyword}"
        }

        let provider = SimpleRemoteProvider(
            key: keyStr,
            name: "自定义: \(keyStr)",
            apiURL: baseURL,
            searchURL: searchURL
        )
        providers.append(provider)
        providerOrigins[keyStr] = "manual"
        loadStatus = "✅ +1"
        isReady = true
        AppLogger.log("Added as direct API: \(keyStr)")
        await pruneUnavailableProviders()

        var urls = UserDefaults.standard.stringArray(forKey: userDefaultsKey) ?? []
        if !urls.contains(sourceURL) { urls.append(sourceURL); UserDefaults.standard.set(urls, forKey: userDefaultsKey) }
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
        for i in (providers.count - added)..<providers.count {
            providerOrigins[providers[i].sourceKey] = "local"
        }
        AppLogger.log("addProviders: +\(added) skip=\(skipped) badType=\(badType) badURL=\(badURL)")
    }

    func removeProvider(key: String) {
        providers.removeAll { $0.sourceKey == key }
        unavailableProviders.removeAll { $0.id == key }
        isReady = !providers.isEmpty
        saveProviderCache()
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
    // MARK: - Remote Passport Verification

    /// Fetch passport file from GitHub and verify user input
    func verifyPassport(_ input: String) async -> Bool {
        guard !input.isEmpty else { return false }

        let repo = "YikR/MediaCenter"
        guard let token = Secrets.gitHubToken else {
            AppLogger.log("Passport verify: no GitHub token")
            return false
        }
        guard let url = URL(string: "https://api.github.com/repos/\(repo)/contents/passport") else { return false }

        var req = URLRequest(url: url)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")

        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, http.statusCode == 200 else {
                AppLogger.log("Passport fetch failed: HTTP \((resp as? HTTPURLResponse)?.statusCode ?? 0)")
                return false
            }
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let contentStr = json["content"] as? String,
                  let decoded = Data(base64Encoded: contentStr.filter { !$0.isNewline }),
                  let fileContent = String(data: decoded, encoding: .utf8) else {
                AppLogger.log("Passport decode failed")
                return false
            }

            let expected = fileContent.trimmingCharacters(in: .whitespacesAndNewlines)
            let given = input.trimmingCharacters(in: .whitespacesAndNewlines)

            if given == expected {
                let hash = stableHash(expected)
                UserDefaults.standard.set(hash, forKey: passportDefaultsKey)
                UserDefaults.standard.set(true, forKey: remoteUnlockedKey)
                isRemoteUnlocked = true
                AppLogger.log("Passport verified OK, unlocking remote sources")
                return true
            } else {
                AppLogger.log("Passport mismatch: expected len=\(expected.count) got len=\(given.count)")
                return false
            }
        } catch {
            AppLogger.log("Passport verify error: \(error.localizedDescription)")
            return false
        }
    }

    /// Auto-verify saved passport on startup (background, non-blocking)
    func autoVerifyPassport() async {
        let savedHash = UserDefaults.standard.string(forKey: passportDefaultsKey)
        let wasUnlocked = UserDefaults.standard.bool(forKey: remoteUnlockedKey)
        guard savedHash != nil || wasUnlocked else {
            AppLogger.log("autoVerifyPassport: no saved passport, remote locked")
            return
        }

        let repo = "YikR/MediaCenter"
        guard let token = Secrets.gitHubToken,
              let url = URL(string: "https://api.github.com/repos/\(repo)/contents/passport") else { return }

        var req = URLRequest(url: url)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")

        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, http.statusCode == 200 else { return }
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let contentStr = json["content"] as? String,
                  let decoded = Data(base64Encoded: contentStr.filter { !$0.isNewline }),
                  let fileContent = String(data: decoded, encoding: .utf8) else { return }

            let currentPassport = fileContent.trimmingCharacters(in: .whitespacesAndNewlines)
            let currentHash = stableHash(currentPassport)

            if currentHash == savedHash {
                isRemoteUnlocked = true
                UserDefaults.standard.set(true, forKey: remoteUnlockedKey)
                AppLogger.log("autoVerifyPassport: remote unlocked (hash match)")
            } else if wasUnlocked && savedHash == nil {
                // Legacy: no hash saved yet, accept current
                isRemoteUnlocked = true
                UserDefaults.standard.set(currentHash, forKey: passportDefaultsKey)
                UserDefaults.standard.set(true, forKey: remoteUnlockedKey)
                AppLogger.log("autoVerifyPassport: remote unlocked (legacy)")
            } else {
                AppLogger.log("autoVerifyPassport: passport changed, clearing saved")
                UserDefaults.standard.removeObject(forKey: passportDefaultsKey)
                UserDefaults.standard.removeObject(forKey: remoteUnlockedKey)
                isRemoteUnlocked = false
            }
        } catch {
            AppLogger.log("autoVerifyPassport error: \(error.localizedDescription)")
        }
    }

    /// Load JSON sources and TVBox config URLs from GitHub remote (sources.json)
    private func loadGitHubRemoteSources() async {
        guard isRemoteUnlocked else {
            AppLogger.log("loadGitHubRemoteSources: remote locked, skipping")
            return
        }
        let repo = "YikR/MediaCenter"
        guard let token = Secrets.gitHubToken else { return }
        guard let url = URL(string: "https://api.github.com/repos/\(repo)/contents/sources.json") else { return }

        var req = URLRequest(url: url)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")

        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, http.statusCode == 200 else { return }

            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let contentStr = json["content"] as? String,
                  let decoded = Data(base64Encoded: contentStr.filter { !$0.isNewline }),
                  let config = try JSONSerialization.jsonObject(with: decoded) as? [String: Any] else { return }

            // 1. Load direct HTTP API sources
            if let sourceList = config["direct_sources"] as? [[String: Any]] {
                for srcDict in sourceList {
                    guard let name = srcDict["name"] as? String,
                          let apiURL = srcDict["api_url"] as? String,
                          let searchURL = srcDict["search_url"] as? String else { continue }
                    let key = srcDict["sourceKey"] as? String ?? name
                    guard !providers.contains(where: { $0.sourceKey == key }) else { continue }
                    let provider = SimpleRemoteProvider(key: key, name: name, apiURL: apiURL, searchURL: searchURL)
                    providers.append(provider)
                    providerOrigins[key] = "remote"
                }
                AppLogger.log("GitHub remote: loaded \(sourceList.count) direct sources")
            }

            // 2. Load TVBox config URLs and parse them
            if let tvboxList = config["tvbox_config_urls"] as? [[String: Any]] {
                var remoteCount = 0
                for item in tvboxList {
                    guard let tbUrl = item["url"] as? String else { continue }
                    do {
                        let tbConfig = try await parser.parseConfig(from: tbUrl)
                        let before = providers.count
                        addProviders(from: tbConfig)
                        let added = providers.count - before
                        for i in before..<providers.count {
                            providerOrigins[providers[i].sourceKey] = "remote"
                        }
                        remoteCount += added
                    } catch { }
                }
                AppLogger.log("GitHub remote TVBox: +\(remoteCount) providers from \(tvboxList.count) configs")
            }
        } catch {
            AppLogger.log("GitHub remote sources failed: \(error.localizedDescription)")
        }
    }
    private func loadSavedSources() async {
        providers.removeAll()
        unavailableProviders.removeAll()
        providerOrigins.removeAll()
        registerBuiltInProviders()

        // Load GitHub remote sources first
        await loadGitHubRemoteSources()

        // Load bundled douban sources
        if let bundledURL = Bundle.main.url(forResource: "douban_sources", withExtension: "json"),
           let data = try? Data(contentsOf: bundledURL),
           let config = try? JSONDecoder().decode(TVBoxConfig.self, from: data) {
            let before = providers.count
            addProviders(from: config)
            for i in before..<providers.count {
                providerOrigins[providers[i].sourceKey] = "local"
            }
            AppLogger.log("Merged bundled douban_sources: +(providers.count) total")
        }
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
                        // Fallback: try cached copy from previous successful load
                        let fileName = u
                            .replacingOccurrences(of: "://", with: "_")
                            .replacingOccurrences(of: "/", with: "_")
                            .appending(".json")
                        let dir = URL.appSupportDir.appendingPathComponent("Sources", isDirectory: true)
                        let cacheURL = dir.appendingPathComponent(fileName)
                        if let cachedData = try? Data(contentsOf: cacheURL),
                           let cachedConfig = try? JSONDecoder().decode(TVBoxConfig.self, from: cachedData) {
                            AppLogger.log("Config loaded from cache: \(u.prefix(40))")
                            return (u, cachedConfig)
                        }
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
        await pruneUnavailableProviders()
        saveProviderCache()
    }

    func reloadAllSources() async {
        AppLogger.log("SourceManager.reloadAllSources: clearing \(providers.count) providers")
        providers.removeAll()
        unavailableProviders.removeAll()
        isReady = false
        totalSitesFound = 0
        directSitesFound = 0
        globalParserURL = nil
        loadStatus = "重新加载..."
        await loadSavedSources()
    }
}
