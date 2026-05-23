import Foundation
import SwiftSoup

final class FQDMHTMLProvider: ResourceProvider {
    let sourceKey = "fqdm_public"
    let sourceName = "番茄动漫(公开目录)"
    let sourceType: SourceType = .direct
    var isHealthy = true
    let baseURL = "https://www.fqdm.cc"
    var parserURL: String?

    private let networkService = NetworkService.shared

    init() {
        self.parserURL = nil
    }

    func search(keyword: String, page: Int) async throws -> [MediaItem] {
        if let searchURL = searchURL(keyword: keyword, page: page) {
            do {
                let data = try await networkService.fetchData(from: searchURL)
                let html = try decodeHTML(data)
                let items = try FQDMHTMLParser.parseSearchHTML(
                    html,
                    sourceKey: sourceKey,
                    baseURL: baseURL
                )
                if !items.isEmpty {
                    return items
                }
            } catch {
                AppLogger.log("FQDM search HTML failed: \(error.localizedDescription)")
            }
        }

        guard let suggestURL = suggestURL(keyword: keyword) else { return [] }
        let data = try await networkService.fetchData(from: suggestURL)
        return try FQDMHTMLParser.parseSuggestJSON(data, sourceKey: sourceKey)
    }

    func getHomeData() async throws -> [Category] {
        guard let url = URL(string: baseURL) else { throw ProviderError.invalidURL }
        let data = try await networkService.fetchData(from: url)
        let html = try decodeHTML(data)
        return try FQDMHTMLParser.parseHomeHTML(html, sourceKey: sourceKey, baseURL: baseURL)
    }

    func getCategories() async throws -> [Category] {
        try await getHomeData()
    }

    func getDetail(id: String) async throws -> MediaDetail {
        guard let url = detailURL(id: id) else { throw ProviderError.invalidURL }
        let data = try await networkService.fetchData(from: url)
        let html = try decodeHTML(data)
        return try FQDMHTMLParser.parseDetailHTML(html, baseURL: baseURL)
    }

    func getPlayUrl(episode: Episode) async throws -> String {
        if episode.url.hasPrefix("http://") || episode.url.hasPrefix("https://") {
            return episode.url
        }
        return FQDMHTMLParser.absoluteURL(for: episode.url, baseURL: baseURL)
    }

    func ping() async -> Bool {
        guard let url = URL(string: baseURL) else {
            isHealthy = false
            return false
        }
        isHealthy = await networkService.ping(url: url)
        return isHealthy
    }

    private func searchURL(keyword: String, page: Int) -> URL? {
        let encoded = keyword.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? keyword
        guard var components = URLComponents(string: baseURL) else { return nil }
        components.path = "/index.php/vod/search/wd/\(encoded).html"
        if page > 1 {
            components.queryItems = [URLQueryItem(name: "page", value: String(page))]
        }
        return components.url
    }

    private func suggestURL(keyword: String) -> URL? {
        guard var components = URLComponents(string: "\(baseURL)/index.php/ajax/suggest") else { return nil }
        components.queryItems = [
            URLQueryItem(name: "mid", value: "1"),
            URLQueryItem(name: "wd", value: keyword)
        ]
        return components.url
    }

    private func detailURL(id: String) -> URL? {
        URL(string: "\(baseURL)/index.php/vod/detail/id/\(id).html")
    }

    private func decodeHTML(_ data: Data) throws -> String {
        if let html = String(data: data, encoding: .utf8) {
            return html
        }
        throw ProviderError.invalidResponse
    }
}

enum FQDMHTMLParser {
    static func parseSuggestJSON(_ data: Data, sourceKey: String) throws -> [MediaItem] {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = json["list"] as? [[String: Any]] else {
            throw ProviderError.invalidResponse
        }

        return list.compactMap { item in
            guard let id = item["id"] else { return nil }
            let name = (item["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !name.isEmpty else { return nil }
            return MediaItem(
                id: String(describing: id),
                name: name,
                cover: item["pic"] as? String ?? "",
                sourceKey: sourceKey
            )
        }
    }

    static func parseSearchHTML(_ html: String, sourceKey: String, baseURL: String) throws -> [MediaItem] {
        let document = try SwiftSoup.parse(html)
        return try document.select(".module-card-item.module-item").compactMap { card in
            guard let detailLink = try card.select(".module-card-item-title a").first() else { return nil }
            let href = try detailLink.attr("href")
            guard let id = extractDetailID(from: href) else { return nil }

            let name = cleanText(try detailLink.text())
            guard !name.isEmpty else { return nil }

            let cover = try firstNonEmptyAttr(in: card, selectors: [
                ".module-card-item-poster img[data-original]",
                ".module-card-item-poster img[src]"
            ], attribute: ["data-original", "src"])

            let note = try card.select(".module-item-note").first().map { cleanText(try $0.text()) }
            let type = try card.select(".module-card-item-class").first().map { cleanText(try $0.text()) }
            let metaText = try card.select(".module-info-item-content").first().map { cleanText(try $0.text()) } ?? ""
            let metaParts = splitMeta(metaText)

            return MediaItem(
                id: id,
                name: name,
                cover: absoluteURL(for: cover, baseURL: baseURL),
                year: metaParts.year,
                area: metaParts.area,
                type: type ?? metaParts.type,
                sourceKey: sourceKey,
                remarks: note
            )
        }
    }

    static func parseHomeHTML(_ html: String, sourceKey: String, baseURL: String) throws -> [Category] {
        let document = try SwiftSoup.parse(html)
        var categories: [Category] = []

        for module in try document.select(".module") {
            guard let titleAnchor = try module.select(".module-heading .module-title a").first() else { continue }
            let categoryName = cleanText(titleAnchor.ownText())
            guard !categoryName.isEmpty else { continue }

            let items = try module.select("a.module-poster-item.module-item").compactMap { card -> MediaItem? in
                let href = try card.attr("href")
                guard let id = extractDetailID(from: href) else { return nil }
                let name = cleanText(try card.attr("title"))
                guard !name.isEmpty else { return nil }

                let cover = try firstNonEmptyAttr(in: card, selectors: [
                    "img[data-original]",
                    "img[src]"
                ], attribute: ["data-original", "src"])
                let note = try card.select(".module-item-note").first().map { cleanText(try $0.text()) }

                return MediaItem(
                    id: id,
                    name: name,
                    cover: absoluteURL(for: cover, baseURL: baseURL),
                    type: categoryName,
                    sourceKey: sourceKey,
                    remarks: note
                )
            }

            if !items.isEmpty {
                categories.append(Category(name: categoryName, items: items))
            }
        }

        return categories
    }

    static func parseDetailHTML(_ html: String, baseURL: String) throws -> MediaDetail {
        let document = try SwiftSoup.parse(html)

        let name = cleanText(try document.select(".module-info-heading h1").first()?.text() ?? "")
        let cover = absoluteURL(
            for: try firstNonEmptyAttr(
                in: document,
                selectors: [".module-info-poster img[data-original]", ".module-info-poster img[src]"],
                attribute: ["data-original", "src"]
            ),
            baseURL: baseURL
        )
        let description = cleanText(
            try document.select(".module-info-introduction-content").first()?.text() ?? ""
        )
        let year = try document.select(".module-info-tag-link a").first().map { cleanText(try $0.text()) }

        let sourceNames = try document.select("#y-playList .module-tab-item").map { tab in
            let dropdown = cleanText(try tab.attr("data-dropdown-value"))
            if !dropdown.isEmpty { return dropdown }
            return cleanText(try tab.text())
        }.filter { !$0.isEmpty }

        let playLists = try document.select(".module-play-list-content.module-play-list-base")
        var sources: [PlaySource] = []

        for (index, list) in playLists.enumerated() {
            let episodes = try list.select("a.module-play-list-link").compactMap { link -> Episode? in
                let href = try link.attr("href")
                guard !href.isEmpty else { return nil }
                let title = cleanText(try link.select("span").first()?.text() ?? link.text())
                guard !title.isEmpty else { return nil }
                return Episode(
                    name: title,
                    url: absoluteURL(for: href, baseURL: baseURL)
                )
            }

            guard !episodes.isEmpty else { continue }
            let sourceName = index < sourceNames.count ? sourceNames[index] : "播放源\(index + 1)"
            sources.append(PlaySource(name: sourceName, sourceKey: nil, episodes: episodes))
        }

        return MediaDetail(
            name: name,
            cover: cover,
            description: description,
            year: year,
            episodes: sources.flatMap(\.episodes),
            sources: sources
        )
    }

    static func absoluteURL(for href: String, baseURL: String) -> String {
        let trimmed = href.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        if trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://") {
            return trimmed
        }
        if trimmed.hasPrefix("//") {
            return "https:\(trimmed)"
        }
        if trimmed.hasPrefix("/") {
            return baseURL + trimmed
        }
        return baseURL + "/" + trimmed
    }

    static func extractDetailID(from href: String) -> String? {
        let pattern = "/vod/detail/id/([0-9]+)\\.html"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(href.startIndex..<href.endIndex, in: href)
        guard let match = regex.firstMatch(in: href, range: range),
              let idRange = Range(match.range(at: 1), in: href) else { return nil }
        return String(href[idRange])
    }

    private static func firstNonEmptyAttr(
        in root: Element,
        selectors: [String],
        attribute: [String]
    ) throws -> String {
        for selector in selectors {
            guard let element = try root.select(selector).first() else { continue }
            for attr in attribute {
                let value = cleanText(try element.attr(attr))
                if !value.isEmpty {
                    return value
                }
            }
        }
        return ""
    }

    private static func splitMeta(_ meta: String) -> (year: String?, area: String?, type: String?) {
        let parts = meta
            .replacingOccurrences(of: " / ", with: "/")
            .split(separator: "/")
            .map { cleanText(String($0)) }
            .filter { !$0.isEmpty }

        let year = parts.first
        let area = parts.count > 1 ? parts[1] : nil
        let type = parts.count > 2 ? parts[2] : nil
        return (year, area, type)
    }

    private static func cleanText(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
