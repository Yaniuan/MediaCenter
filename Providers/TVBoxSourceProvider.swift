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

    // MARK: - Search

    func search(keyword: String, page: Int = 1) async throws -> [MediaItem] {
        var components = URLComponents(string: baseURL)
        components?.queryItems = [
            URLQueryItem(name: "ac", value: "search"),
            URLQueryItem(name: "wd", value: keyword),
            URLQueryItem(name: "pg", value: String(page))
        ]
        guard let url = components?.url else {
            throw ProviderError.invalidURL
        }
        let data = try await networkService.fetchData(from: url)
        let json = try JSONSerialization.jsonObject(with: data)

        guard let dict = json as? [String: Any],
              let list = dict["list"] as? [[String: Any]] else {
            return []
        }

        var items: [MediaItem] = []
        for itemDict in list {
            var mutable = itemDict
            mutable["sourceKey"] = sourceKey
            let itemData = try JSONSerialization.data(withJSONObject: mutable)
            let item = try JSONDecoder().decode(MediaItem.self, from: itemData)
            items.append(item)
        }
        return items
    }

    // MARK: - Home Data

    func getHomeData() async throws -> [Category] {
        guard let url = URL(string: baseURL) else {
            throw ProviderError.invalidURL
        }
        let data = try await networkService.fetchData(from: url)
        let json = try JSONSerialization.jsonObject(with: data)

        guard let dict = json as? [String: Any],
              let classList = dict["class"] as? [[String: Any]] else {
            return try await getCategories()
        }

        // Home page: class list with items
        var categories: [Category] = []
        for classDict in classList {
            guard let typeName = classDict["type_name"] as? String else { continue }
            if let typeId = classDict["type_id"] as? String {
                // Fetch items for this category
                let catItems = try await fetchCategoryItems(typeId: typeId)
                if !catItems.isEmpty {
                    let cat = Category(name: typeName, items: catItems)
                    categories.append(cat)
                }
            }
        }
        return categories
    }

    // MARK: - Categories

    func getCategories() async throws -> [Category] {
        guard let url = URL(string: baseURL) else {
            throw ProviderError.invalidURL
        }
        let data = try await networkService.fetchData(from: url)
        let json = try JSONSerialization.jsonObject(with: data)

        guard let dict = json as? [String: Any],
              let classList = dict["class"] as? [[String: Any]] else {
            return []
        }

        // Class list without items (just metadata)
        var categories: [Category] = []
        for classDict in classList {
            if let typeName = classDict["type_name"] as? String {
                let cat = Category(name: typeName, items: [])
                categories.append(cat)
            }
        }
        return categories
    }

    private func fetchCategoryItems(typeId: String) async throws -> [MediaItem] {
        var components = URLComponents(string: baseURL)
        components?.queryItems = [
            URLQueryItem(name: "ac", value: "videolist"),
            URLQueryItem(name: "t", value: typeId),
            URLQueryItem(name: "pg", value: "1")
        ]
        guard let url = components?.url else { return [] }
        let data = try await networkService.fetchData(from: url)
        let json = try JSONSerialization.jsonObject(with: data)

        guard let dict = json as? [String: Any],
              let list = dict["list"] as? [[String: Any]] else {
            return []
        }

        var items: [MediaItem] = []
        for itemDict in list {
            var mutable = itemDict
            mutable["sourceKey"] = sourceKey
            let itemData = try JSONSerialization.data(withJSONObject: mutable)
            let item = try JSONDecoder().decode(MediaItem.self, from: itemData)
            items.append(item)
        }
        return items
    }

    // MARK: - Detail

    func getDetail(id: String) async throws -> MediaDetail {
        var components = URLComponents(string: baseURL)
        components?.queryItems = [
            URLQueryItem(name: "ac", value: "videolist"),
            URLQueryItem(name: "ids", value: id)
        ]
        guard let url = components?.url else {
            throw ProviderError.invalidURL
        }
        let data = try await networkService.fetchData(from: url)
        let json = try JSONSerialization.jsonObject(with: data)

        guard let dict = json as? [String: Any],
              let list = dict["list"] as? [[String: Any]],
              let first = list.first else {
            throw ProviderError.dataNotFound
        }

        let name = first["vod_name"] as? String ?? ""
        let cover = first["vod_pic"] as? String ?? ""
        let description = first["vod_content"] as? String ?? ""
        let year = first["vod_year"] as? String

        // Parse vod_play_url into [PlaySource]
        let playURLRaw = first["vod_play_url"] as? String ?? ""
        let sources = parsePlayURL(playURLRaw)

        let allEpisodes = sources.flatMap { $0.episodes }

        return MediaDetail(
            name: name,
            cover: cover,
            description: description,
            year: year,
            episodes: allEpisodes,
            sources: sources
        )
    }

    /// Parse the TVBox vod_play_url format:
    /// Format: "Source1$Episode1$url1#Episode2$url2$$$Source2$Episode1$url1#..."
    /// $$$ separates sources, $ separates fields within a source, # separates episodes
    private func parsePlayURL(_ raw: String) -> [PlaySource] {
        guard !raw.isEmpty else { return [] }

        var sources: [PlaySource] = []

        let sourceSegments = raw.components(separatedBy: "$$$")
        for segment in sourceSegments {
            guard !segment.isEmpty else { continue }

            let parts = segment.components(separatedBy: "$")
            guard parts.count >= 2 else { continue }

            let sourceName = parts[0]
            var episodes: [Episode] = []

            // Remaining parts are name/url pairs
            let remainingParts = Array(parts.dropFirst())
            var i = 0
            while i + 1 < remainingParts.count {
                let epName = remainingParts[i]
                let epURL = remainingParts[i + 1]
                if !epURL.isEmpty {
                    episodes.append(Episode(name: epName, url: epURL))
                }
                i += 2
            }

            if !episodes.isEmpty {
                sources.append(PlaySource(name: sourceName, episodes: episodes))
            }
        }

        // If no $$$ separators found, try with # only (single source)
        if sources.isEmpty {
            let hashSegments = raw.components(separatedBy: "#")
            var episodes: [Episode] = []
            for seg in hashSegments {
                let parts = seg.components(separatedBy: "$")
                if parts.count >= 2 && !parts[1].isEmpty {
                    episodes.append(Episode(name: parts[0], url: parts[1]))
                }
            }
            if !episodes.isEmpty {
                sources.append(PlaySource(name: "默认线路", episodes: episodes))
            }
        }

        return sources
    }

    // MARK: - Get Play URL

    func getPlayUrl(episode: Episode) async throws -> String {
        if let parser = parserURL, !parser.isEmpty {
            // If parser is configured, prepend it
            let encodedURL = episode.url.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? episode.url
            return parser + encodedURL
        }
        return episode.url
    }

    // MARK: - Health Check

    func ping() async -> Bool {
        guard let url = URL(string: baseURL) else {
            isHealthy = false
            return false
        }
        isHealthy = await networkService.ping(url: url)
        return isHealthy
    }
}

// MARK: - Errors

enum ProviderError: LocalizedError {
    case invalidURL
    case dataNotFound
    case networkTimeout

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "无效的请求地址"
        case .dataNotFound: return "未找到数据"
        case .networkTimeout: return "网络请求超时"
        }
    }
}
