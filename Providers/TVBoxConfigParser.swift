import Foundation

actor TVBoxConfigParser {
    private let networkService = NetworkService.shared

    func parseConfig(from urlString: String) async throws -> TVBoxConfig {
        let url: URL
        if urlString.hasPrefix("http") {
            guard let u = URL(string: urlString) else { throw ParserError.invalidURL }
            url = u
        } else {
            // Local file
            url = URL(fileURLWithPath: urlString)
        }

        let data: Data
        if url.isFileURL {
            data = try Data(contentsOf: url)
        } else {
            data = try await networkService.fetchData(from: url)
        }

        // Strip JS-style comments (// ...) which are common in TVBox configs
        let rawString = String(data: data, encoding: .utf8) ?? ""
        let cleaned = stripComments(rawString)
        guard let cleanData = cleaned.data(using: .utf8) else {
            throw ParserError.invalidFormat
        }

        let json = try JSONSerialization.jsonObject(with: cleanData)

        var allSpiders: [String] = []
        var allSites: [SourceConfig] = []
        var allParsers: [TVBoxConfig.ParserConfig] = []

        if let array = json as? [[String: Any]] {
            for sub in array {
                try parseSubConfig(sub, into: &allSpiders, sites: &allSites, parsers: &allParsers)
            }
        } else if let dict = json as? [String: Any] {
            try parseSubConfig(dict, into: &allSpiders, sites: &allSites, parsers: &allParsers)
        } else {
            throw ParserError.invalidFormat
        }

        var seen = Set<String>()
        allSites = allSites.filter { seen.insert($0.key).inserted }

        return TVBoxConfig(spiders: allSpiders, sites: allSites, parsers: allParsers)
    }

    /// Remove // single-line comments from JSON-like text
    private func stripComments(_ text: String) -> String {
        var result = ""
        let lines = text.components(separatedBy: "\n")
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("//") {
                continue // Skip comment-only lines
            }
            // Remove inline // comments (but not inside strings)
            if let commentRange = line.range(of: "//") {
                let before = String(line[..<commentRange.lowerBound])
                if !before.isEmpty {
                    result += before + "\n"
                }
            } else {
                result += line + "\n"
            }
        }
        return result
    }

    private func parseSubConfig(_ dict: [String: Any],
                                 into spiders: inout [String],
                                 sites: inout [SourceConfig],
                                 parsers: inout [TVBoxConfig.ParserConfig]) throws {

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

        if let parsersArray = dict["parses"] as? [[String: Any]] {
            for parserDict in parsersArray {
                if let name = parserDict["name"] as? String,
                   let url = parserDict["url"] as? String {
                    parsers.append(TVBoxConfig.ParserConfig(name: name, url: url, type: parserDict["type"] as? String))
                }
            }
        }
    }
}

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
