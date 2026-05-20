import Foundation

final class TVBoxSourceProvider: ResourceProvider {
    let sourceKey: String; let sourceName: String
    let sourceType: SourceType; var isHealthy: Bool = true
    let baseURL: String; var parserURL: String?
    private let config: SourceConfig
    private let networkService = NetworkService.shared

    init(config: SourceConfig, parserURL: String?) {
        self.config = config; self.sourceKey = config.key
        self.sourceName = config.name
        self.sourceType = SourceType(rawValue: config.type) ?? .direct
        self.baseURL = config.api; self.parserURL = parserURL
    }

    func getHomeData() async throws -> [Category] {
        let data = try await apiRequest(params: [("ac", "list")])

        guard let dict = jsonDict(from: data) else { throw ProviderError.invalidResponse }
        guard let list = dict["list"] as? [[String: Any]] else { return [] }
        guard !list.isEmpty else { return [] }

        var categoryMap: [String: [MediaItem]] = [:]
        for itemDict in list {
            guard let typeName = itemDict["type_name"] as? String, !typeName.isEmpty else { continue }
            guard let vodId = itemDict["vod_id"] else { continue }
            let idStr = String(describing: vodId)
            let nameStr = itemDict["vod_name"] as? String ?? ""
            let coverStr = itemDict["vod_pic"] as? String ?? ""
            let yearStr = itemDict["vod_year"] as? String
            let typeStr = typeName
            let remarksStr = itemDict["vod_remarks"] as? String

            let item = MediaItem(
                id: idStr, name: nameStr, cover: coverStr,
                year: yearStr, type: typeStr,
                sourceKey: sourceKey, remarks: remarksStr
            )
            categoryMap[typeName, default: []].append(item)
        }

        return categoryMap.map { Category(name: $0.key, items: $0.value) }.sorted { $0.name < $1.name }
    }

    func search(keyword: String, page: Int = 1) async throws -> [MediaItem] {
        let data = try await apiRequest(params: [("ac", "search"), ("wd", keyword), ("pg", String(page))])
        guard let dict = jsonDict(from: data), let list = dict["list"] as? [[String: Any]] else { return [] }
        return list.compactMap { itemDict in
            guard let vid = itemDict["vod_id"] else { return nil }
            return MediaItem(id: String(describing: vid),
                name: itemDict["vod_name"] as? String ?? "",
                cover: itemDict["vod_pic"] as? String ?? "",
                year: itemDict["vod_year"] as? String,
                type: (itemDict["type_name"] as? String) ?? (itemDict["vod_type"] as? String),
                sourceKey: sourceKey,
                remarks: itemDict["vod_remarks"] as? String)
        }
    }

    func getCategories() async throws -> [Category] { try await getHomeData() }

    func getDetail(id: String) async throws -> MediaDetail {
        let data = try await apiRequest(params: [("ac", "videolist"), ("ids", id)])
        guard let dict = jsonDict(from: data), let list = dict["list"] as? [[String: Any]], let f = list.first
        else { throw ProviderError.dataNotFound }
        let sources = parsePlayURL(f["vod_play_url"] as? String ?? "")
        return MediaDetail(name: f["vod_name"] as? String ?? "", cover: f["vod_pic"] as? String ?? "",
                           description: f["vod_content"] as? String ?? "", year: f["vod_year"] as? String,
                           episodes: sources.flatMap(\.episodes), sources: sources)
    }

    func getPlayUrl(episode: Episode) async throws -> String {
        let raw = episode.url
        AppLogger.log("getPlayUrl raw: \(raw.prefix(120))")

        // If already a full URL that looks like a direct video (m3u8/mp4/ts/flv), use it
        if raw.hasPrefix("http://") || raw.hasPrefix("https://") {
            let lower = raw.lowercased()
            if lower.contains(".m3u8") || lower.contains(".mp4") || lower.contains(".ts") || lower.contains(".flv") {
                AppLogger.log("getPlayUrl direct video: \(raw.prefix(100))")
                return raw
            }
            // Could be a play page URL - try parser first if available
            if let p = parserURL, !p.isEmpty {
                let encoded = raw.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? raw
                let final = p + encoded
                AppLogger.log("getPlayUrl http via parser: \(final.prefix(120))")
                return final
            }
            AppLogger.log("getPlayUrl direct (no parser): \(raw.prefix(100))")
            return raw
        }

        // Relative URL: prepend base URL
        if let apiURL = URL(string: baseURL) {
            var components = URLComponents()
            components.scheme = apiURL.scheme
            components.host = apiURL.host
            components.port = apiURL.port
            if raw.hasPrefix("/") {
                components.path = raw
            } else {
                // Path relative to API base path
                let basePath = apiURL.path.hasSuffix("/") ? apiURL.path : (apiURL.path as NSString).deletingLastPathComponent + "/"
                components.path = basePath + raw
            }
            if let final = components.string {
                AppLogger.log("getPlayUrl relative: \(final.prefix(100))")
                return final
            }
        }

        // Parser as last resort
        if let p = parserURL, !p.isEmpty {
            let encoded = raw.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? raw
            let final = p + encoded
            AppLogger.log("getPlayUrl via parser (fallback): \(final.prefix(120))")
            return final
        }

        AppLogger.log("getPlayUrl raw return: \(raw.prefix(100))")
        return raw
    }

    func ping() async -> Bool {
        guard let u = URL(string: baseURL) else { isHealthy = false; return false }
        isHealthy = await networkService.ping(url: u); return isHealthy
    }

    private func apiRequest(params: [(String, String)]) async throws -> Data {
        guard var c = URLComponents(string: baseURL) else { throw ProviderError.invalidURL }
        c.queryItems = params.map { URLQueryItem(name: $0.0, value: $0.1) }
        guard let u = c.url else { throw ProviderError.invalidURL }
        return try await networkService.fetchData(from: u)
    }

    private func jsonDict(from data: Data) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    private func parsePlayURL(_ raw: String) -> [PlaySource] {
        guard !raw.isEmpty else { return [] }
        var sources: [PlaySource] = []
        let segs = raw.components(separatedBy: "$$$")
        if segs.count > 1 {
            for seg in segs where !seg.isEmpty {
                let parts = seg.components(separatedBy: "$")
                guard parts.count >= 2 else { continue }
                var episodes: [Episode] = []
                var i = 1
                while i + 1 < parts.count {
                    if !parts[i+1].isEmpty { episodes.append(Episode(name: parts[i], url: parts[i+1])) }
                    i += 2
                }
                if !episodes.isEmpty { sources.append(PlaySource(name: parts[0], episodes: episodes)) }
            }
        } else {
            var episodes: [Episode] = []
            for hp in raw.components(separatedBy: "#") {
                let p = hp.components(separatedBy: "$")
                if p.count >= 2 && !p[1].isEmpty { episodes.append(Episode(name: p[0], url: p[1])) }
            }
            if !episodes.isEmpty { sources.append(PlaySource(name: "默认", episodes: episodes)) }
        }
        return sources
    }
}

enum ProviderError: LocalizedError {
    case invalidURL, dataNotFound, invalidResponse
    var errorDescription: String? {
        switch self {
        case .invalidURL: return "无效API地址"
        case .dataNotFound: return "未找到数据"
        case .invalidResponse: return "API返回格式错误"
        }
    }
}
