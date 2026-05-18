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

        guard let dict = jsonDict(from: data),
              let list = dict["list"] as? [[String: Any]] else {
            return []
        }

        var categoryMap: [String: [MediaItem]] = [:]
        for itemDict in list {
            guard let typeName = itemDict["type_name"] as? String, !typeName.isEmpty else { continue }
            var mutable = itemDict
            mutable["sourceKey"] = sourceKey
            if let item = try? decodeItem(mutable) {
                categoryMap[typeName, default: []].append(item)
            }
        }

        return categoryMap.map { Category(name: $0.key, items: $0.value) }
            .sorted { $0.name < $1.name }
    }

    func search(keyword: String, page: Int = 1) async throws -> [MediaItem] {
        let data = try await apiRequest(params: [
            ("ac", "search"), ("wd", keyword), ("pg", String(page))
        ])

        guard let dict = jsonDict(from: data),
              let list = dict["list"] as? [[String: Any]] else { return [] }

        return list.compactMap { itemDict in
            var mutable = itemDict; mutable["sourceKey"] = sourceKey
            return try? decodeItem(mutable)
        }
    }

    func getCategories() async throws -> [Category] {
        return try await getHomeData()
    }

    func getDetail(id: String) async throws -> MediaDetail {
        let data = try await apiRequest(params: [("ac", "videolist"), ("ids", id)])

        guard let dict = jsonDict(from: data),
              let list = dict["list"] as? [[String: Any]],
              let first = list.first else {
            throw ProviderError.dataNotFound
        }

        let name = first["vod_name"] as? String ?? ""
        let cover = first["vod_pic"] as? String ?? ""
        let description = first["vod_content"] as? String ?? ""
        let year = first["vod_year"] as? String
        let playURLRaw = first["vod_play_url"] as? String ?? ""
        let sources = parsePlayURL(playURLRaw)

        return MediaDetail(
            name: name, cover: cover, description: description,
            year: year,
            episodes: sources.flatMap { $0.episodes },
            sources: sources
        )
    }

    func getPlayUrl(episode: Episode) async throws -> String {
        if let parser = parserURL, !parser.isEmpty {
            let encodedURL = episode.url.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? episode.url
            return parser + encodedURL
        }
        return episode.url
    }

    func ping() async -> Bool {
        guard let url = URL(string: baseURL) else { isHealthy = false; return false }
        isHealthy = await networkService.ping(url: url)
        return isHealthy
    }

    // MARK: Helpers

    private func apiRequest(params: [(String, String)]) async throws -> Data {
        guard var components = URLComponents(string: baseURL) else {
            throw ProviderError.invalidURL
        }
        components.queryItems = params.map { URLQueryItem(name: $0.0, value: $0.1) }
        guard let url = components.url else { throw ProviderError.invalidURL }
        return try await networkService.fetchData(from: url)
    }

    private func jsonDict(from data: Data) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    private func decodeItem(_ dict: [String: Any]) throws -> MediaItem {
        let itemData = try JSONSerialization.data(withJSONObject: dict)
        return try JSONDecoder().decode(MediaItem.self, from: itemData)
    }

    private func parsePlayURL(_ raw: String) -> [PlaySource] {
        guard !raw.isEmpty else { return [] }
        var sources: [PlaySource] = []

        let sourceSegments = raw.components(separatedBy: "$$$")
        if sourceSegments.count > 1 {
            for segment in sourceSegments where !segment.isEmpty {
                let parts = segment.components(separatedBy: "$")
                guard parts.count >= 2 else { continue }
                let sourceName = parts[0]
                var episodes: [Episode] = []
                let remaining = Array(parts.dropFirst())
                var i = 0
                while i + 1 < remaining.count {
                    if !remaining[i+1].isEmpty {
                        episodes.append(Episode(name: remaining[i], url: remaining[i+1]))
                    }
                    i += 2
                }
                if !episodes.isEmpty { sources.append(PlaySource(name: sourceName, episodes: episodes)) }
            }
        } else {
            let hashSegments = raw.components(separatedBy: "#")
            var episodes: [Episode] = []
            for seg in hashSegments {
                let parts = seg.components(separatedBy: "$")
                if parts.count >= 2 && !parts[1].isEmpty {
                    episodes.append(Episode(name: parts[0], url: parts[1]))
                }
            }
            if !episodes.isEmpty { sources.append(PlaySource(name: "默认", episodes: episodes)) }
        }
        return sources
    }
}

enum ProviderError: LocalizedError {
    case invalidURL, dataNotFound
    var errorDescription: String? {
        switch self {
        case .invalidURL: return "无效的请求地址"
        case .dataNotFound: return "未找到数据"
        }
    }
}
