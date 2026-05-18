import Foundation

actor TVBoxConfigParser {
    private let networkService = NetworkService.shared

    /// Parse TVBox configuration from a remote URL (single or multi-warehouse format)
    func parseConfig(from urlString: String) async throws -> TVBoxConfig {
        guard let url = URL(string: urlString) else {
            throw ParserError.invalidURL
        }
        let data = try await networkService.fetchData(from: url)
        let json = try JSONSerialization.jsonObject(with: data)

        var allSpiders: [String] = []
        var allSites: [SourceConfig] = []
        var allParsers: [TVBoxConfig.ParserConfig] = []

        if let array = json as? [[String: Any]] {
            // Multi-warehouse format
            for sub in array {
                try parseSubConfig(sub, into: &allSpiders, sites: &allSites, parsers: &allParsers)
            }
        } else if let dict = json as? [String: Any] {
            // Single warehouse format
            try parseSubConfig(dict, into: &allSpiders, sites: &allSites, parsers: &allParsers)
        } else {
            throw ParserError.invalidFormat
        }

        // Deduplicate sites by key, keeping first occurrence
        var seen = Set<String>()
        allSites = allSites.filter { seen.insert($0.key).inserted }

        return TVBoxConfig(spiders: allSpiders, sites: allSites, parsers: allParsers)
    }

    private func parseSubConfig(_ dict: [String: Any],
                                 into spiders: inout [String],
                                 sites: inout [SourceConfig],
                                 parsers: inout [TVBoxConfig.ParserConfig]) throws {

        // Parse spider (JAR package URLs)
        if let spiderValue = dict["spider"] {
            let spiderStrings: [String]
            if let str = spiderValue as? String {
                spiderStrings = str.components(separatedBy: ";").filter { !$0.isEmpty }
            } else if let arr = spiderValue as? [String] {
                spiderStrings = arr
            } else {
                spiderStrings = []
            }
            spiders.append(contentsOf: spiderStrings)
        }

        // Parse sites array
        if let sitesArray = dict["sites"] as? [[String: Any]] {
            for siteDict in sitesArray {
                guard let key = siteDict["key"] as? String else { continue }

                let config = SourceConfig(
                    key: key,
                    name: siteDict["name"] as? String ?? key,
                    type: String(describing: siteDict["type"] ?? "0"),
                    api: siteDict["api"] as? String ?? "",
                    searchable: siteDict["searchable"] as? String,
                    quickSearch: siteDict["quickSearch"] as? String,
                    jar: siteDict["jar"] as? String,
                    ext: siteDict["ext"] as? String,
                    categories: siteDict["categories"] as? String
                )
                sites.append(config)
            }
        }

        // Parse parsers (playback URL resolvers)
        if let parsersArray = dict["parses"] as? [[String: Any]] {
            for parserDict in parsersArray {
                if let name = parserDict["name"] as? String,
                   let url = parserDict["url"] as? String {
                    let type = parserDict["type"] as? String
                    parsers.append(TVBoxConfig.ParserConfig(name: name, url: url, type: type))
                }
            }
        }
    }
}

// MARK: - Errors

enum ParserError: LocalizedError {
    case invalidURL
    case invalidFormat

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "无效的配置URL"
        case .invalidFormat: return "无法解析的配置格式"
        }
    }
}
