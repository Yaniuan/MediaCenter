import Foundation

final class TVBoxSourceProvider: ResourceProvider {
    let sourceKey: String
    let sourceName: String
    let sourceType: SourceType
    var isHealthy: Bool = true
    let baseURL: String
    let parserURL: String?

    private let config: SourceConfig
    private let networkService = NetworkService.shared

    init(config: SourceConfig, parserURL: String?) {
        self.config = config
        self.sourceKey = config.key
        self.sourceName = config.name
        self.sourceType = SourceType(rawValue: config.type) ?? .direct
        self.baseURL = config.api
        self.parserURL = parserURL
    }

    func getHomeData() async throws -> [Category] {
        let data = try await apiRequest(params: [("ac", "list")])
        guard let dict = jsonDict(from: data) else { throw ProviderError.invalidResponse }
        guard let list = dict["list"] as? [[String: Any]], !list.isEmpty else { return [] }

        var categoryMap: [String: [MediaItem]] = [:]
        for itemDict in list {
            guard let typeName = itemDict["type_name"] as? String, !typeName.isEmpty else { continue }
            var mutable = itemDict
            mutable["sourceKey"] = sourceKey
            if let item = try? decodeItem(mutable) {
                categoryMap[typeName, default: []].append(item)
            }
        }
        return categoryMap.map { Category(name: $0.key, items: $0.value) }.sorted { $0.name < $1.name }
    }

    func search(keyword: String, page: Int = 1) async throws -> [MediaItem] {
        let data = try await apiRequest(params: [("ac", "search"), ("wd", keyword), ("pg", String(page))])
        guard let dict = jsonDict(from: data), let list = dict["list"] as? [[String: Any]] else { return [] }
        return list.compactMap { itemDict in
            var mutable = itemDict; mutable["sourceKey"] = sourceKey
            return try? decodeItem(mutable)
        }
    }

    func getCategories() async throws -> [Category] { try await getHomeData() }

    func getDetail(id: String) async throws -> MediaDetail {
        let data = try await apiRequest(params: [("ac", "videolist"), ("ids", id)])
        guard let dict = jsonDict(from: data), let list = dict["list"] as? [[String: Any]], let first = list.first
        else { throw ProviderError.dataNotFound }

        let sources = parsePlayURL(first["vod_play_url"] as? String ?? "")
        return MediaDetail(
            name: first["vod_name"] as? String ?? "",
            cover: first["vod_pic"] as? String ?? "",
            description: first["vod_content"] as? String ?? "",
            year: first["vod_year"] as? String,
            episodes: sources.flatMap(\.episodes),
            sources: sources
        )
    }

    func getPlayUrl(episode: Episode) async throws -> String {
        if let parser = parserURL, !parser.isEmpty {
            return parser + (episode.url.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? episode.url)
        }
        return episode.url
    }

    func ping() async -> Bool {
        guard let url = URL(string: baseURL) else { isHealthy = false; return false }
        isHealthy = await networkService.ping(url: url)
        return isHealthy
    }

    // MARK: - Helpers

    private func apiRequest(params: [(String, String)]) async throws -> Data {
        guard var c = URLComponents(string: baseURL) else { throw ProviderError.invalidURL }
        c.queryItems = params.map { URLQueryItem(name: $0.0, value: $0.1) }
        guard let url = c.url else { throw ProviderError.invalidURL }
        return try await networkService.fetchData(from: url)
    }

    private func jsonDict(from data: Data) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    private func decodeItem(_ dict: [String: Any]) throws -> MediaItem {
        try JSONDecoder().decode(MediaItem.self, from: JSONSerialization.data(withJSONObject: dict))
    }

    private func parsePlayURL(_ raw: String) -> [PlaySource] {
        guard !raw.isEmpty else { return [] }
        var sources: [PlaySource] = []

        let segs = raw.components(separatedBy: "$$$")
        if segs.count > 1 {
            for seg in segs where !seg.isEmpty {
                let parts = seg.components(separatedBy: "$")
                guard parts.count >= 2 else { continue }
                let sourceName = parts[0]
                var episodes: [Episode] = []
                var i = 1
                while i + 1 < parts.count {
                    let epName = parts[i]
                    let epURL = parts[i + 1]
                    if !epURL.isEmpty {
                        episodes.append(Episode(name: epName, url: epURL))
                    }
                    i += 2
                }
                if !episodes.isEmpty {
                    sources.append(PlaySource(name: sourceName, episodes: episodes))
                }
            }
        } else {
            var episodes: [Episode] = []
            let hashParts = raw.components(separatedBy: "#")
            for hp in hashParts {
                let p = hp.components(separatedBy: "$")
                if p.count >= 2 && !p[1].isEmpty {
                    episodes.append(Episode(name: p[0], url: p[1]))
                }
            }
            if !episodes.isEmpty {
                sources.append(PlaySource(name: "默认", episodes: episodes))
            }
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
