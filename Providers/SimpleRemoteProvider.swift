import Foundation

/// Lightweight provider for simple HTTP API sources loaded from GitHub remote
final class SimpleRemoteProvider: ResourceProvider {
    let sourceKey: String
    let sourceName: String
    let sourceType: SourceType = .direct
    var isHealthy: Bool = true
    let baseURL: String
    var parserURL: String?
    let searchURLTemplate: String
    private let apiURL: String

    init(key: String, name: String, apiURL: String, searchURL: String) {
        self.sourceKey = key
        self.sourceName = name
        self.apiURL = apiURL
        self.baseURL = apiURL
        self.searchURLTemplate = searchURL
        self.parserURL = nil
    }

    func search(keyword: String, page: Int) async throws -> [MediaItem] {
        let urlStr = searchURLTemplate.replacingOccurrences(of: "{keyword}", with: keyword.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? keyword)
        guard let url = URL(string: urlStr) else { return [] }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8

        let (data, _) = try await URLSession.shared.data(for: req)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = json["list"] as? [[String: Any]] else { return [] }

        return list.compactMap { item in
            guard let name = item["vod_name"] as? String else { return nil }
            return MediaItem(
                id: item["vod_id"] as? String ?? name,
                name: name,
                cover: item["vod_pic"] as? String ?? "",
                type: item["type_name"] as? String,
                sourceKey: sourceKey,
                remarks: item["vod_remarks"] as? String
            )
        }
    }

    func getHomeData() async throws -> [Category] { [] }
    func getCategories() async throws -> [Category] { [] }

    func getDetail(id: String) async throws -> MediaDetail {
        guard let url = URL(string: apiURL + "?ac=detail&ids=\(id)") else {
            throw NSError(domain: "SimpleRemoteProvider", code: -1)
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        let (data, _) = try await URLSession.shared.data(for: req)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = json["list"] as? [[String: Any]],
              let detail = list.first else {
            throw NSError(domain: "SimpleRemoteProvider", code: -2)
        }

        let playUrl = detail["vod_play_url"] as? String ?? ""
        let groups = playUrl.components(separatedBy: "#").filter { !$0.isEmpty }
        let eps: [Episode] = groups.compactMap { g in
            let parts = g.components(separatedBy: "$")
            guard parts.count >= 2 else { return nil }
            return Episode(name: parts[0].trimmingCharacters(in: .whitespaces), url: parts[1].trimmingCharacters(in: .whitespaces))
        }

        return MediaDetail(
            name: detail["vod_name"] as? String ?? "",
            cover: detail["vod_pic"] as? String ?? "",
            description: detail["vod_content"] as? String ?? "",
            year: detail["vod_year"] as? String,
            episodes: eps,
            sources: []
        )
    }

    func getPlayUrl(episode: Episode) async throws -> String {
        let raw = episode.url.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.hasPrefix("http://") || raw.hasPrefix("https://") {
            if PlayerViewModel.looksLikeDirectMediaURL(raw) {
                return raw
            }
            if let parserURL, !parserURL.isEmpty {
                let encoded = raw.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? raw
                return parserURL + encoded
            }
            return raw
        }

        if let apiBase = URL(string: apiURL) {
            var components = URLComponents()
            components.scheme = apiBase.scheme
            components.host = apiBase.host
            components.port = apiBase.port
            if raw.hasPrefix("/") {
                components.path = raw
            } else {
                let basePath = apiBase.path.hasSuffix("/") ? apiBase.path : (apiBase.path as NSString).deletingLastPathComponent + "/"
                components.path = basePath + raw
            }
            if let resolved = components.string {
                return resolved
            }
        }

        if let parserURL, !parserURL.isEmpty {
            let encoded = raw.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? raw
            return parserURL + encoded
        }

        return raw
    }

    func ping() async -> Bool {
        guard let url = URL(string: apiURL) else { return false }
        var req = URLRequest(url: url)
        req.timeoutInterval = 5
        do {
            let (_, resp) = try await URLSession.shared.data(for: req)
            return (resp as? HTTPURLResponse)?.statusCode == 200
        } catch {
            return false
        }
    }
}
