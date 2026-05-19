import Foundation

actor TVBoxConfigParser {
    private let networkService = NetworkService.shared

    func parseConfig(from urlString: String) async throws -> TVBoxConfig {
        let url: URL
        if urlString.hasPrefix("http") {
            // 1. Try direct — Swift natively handles Chinese hostnames (→ Punycode)
            if let u = URL(string: urlString) {
                url = u
            } else {
                // 2. Fallback: encode only the path+query, keep hostname as-is
                //    (percent-encoded hostnames break DNS because Punycode is needed)
                var enc = urlString
                if let schemeEnd = urlString.range(of: "://") {
                    let afterScheme = urlString[schemeEnd.upperBound...]
                    if let pathStart = afterScheme.firstIndex(of: "/") {
                        let hostPart = String(urlString[...urlString.index(before: pathStart)])
                        let pathQuery = String(urlString[pathStart...])
                        var allowed = CharacterSet.urlPathAllowed
                        allowed.insert(charactersIn: "?&=#%")
                        if let encodedPath = pathQuery.addingPercentEncoding(withAllowedCharacters: allowed) {
                            enc = hostPart + encodedPath
                        }
                    }
                }
                guard let u = URL(string: enc) else {
                    AppLogger.log("Parser invalid URL: \(urlString.prefix(80))")
                    throw ParserError.invalidURL
                }
                url = u
            }
        } else {
            url = URL(fileURLWithPath: urlString)
        }

        let data: Data
        if url.isFileURL { data = try Data(contentsOf: url) }
        else { data = try await networkService.fetchData(from: url) }

        let rawString = String(data: data, encoding: .utf8) ?? ""
        let sanitized = sanitizeJSON(rawString)
        guard let cleanData = sanitized.data(using: .utf8) else { throw ParserError.invalidFormat }

        let json = try JSONSerialization.jsonObject(with: cleanData)
        return try buildConfig(from: json)
    }

    // MARK: - Sanitization

    private func sanitizeJSON(_ text: String) -> String {
        var lines = text.components(separatedBy: "\n")
        lines = lines.filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
        lines = lines.map { line in
            guard let range = findCommentRange(in: line) else { return line }
            return String(line[..<range.lowerBound])
        }
        var result = lines.joined(separator: "\n")
        result = escapeControlCharsInStrings(result)
        return result
    }

    private func findCommentRange(in line: String) -> Range<String.Index>? {
        var inString = false; var escaped = false; var prevChar: Character = "\0"
        for i in line.indices {
            let c = line[i]; defer { prevChar = c }
            if escaped { escaped = false; continue }
            if c == "\\" && inString { escaped = true; continue }
            if c == "\"" { inString.toggle(); continue }
            if !inString && c == "/" {
                let next = line.index(after: i)
                if next < line.endIndex && line[next] == "/" && prevChar != ":" {
                    return i..<line.endIndex
                }
            }
        }
        return nil
    }

    private func escapeControlCharsInStrings(_ text: String) -> String {
        var result = ""; var inString = false; var escaped = false
        for c in text {
            if escaped { result.append(c); escaped = false; continue }
            if c == "\\" && inString { result.append(c); escaped = true; continue }
            if c == "\"" { inString.toggle(); result.append(c); continue }
            if inString {
                let code = c.asciiValue ?? 0
                if code > 0 && code < 0x20 && c != "\t" && c != "\r" && c != "\n" {
                    result.append(String(format: "\\u%04x", code)); continue
                }
            }
            result.append(c)
        }
        return result
    }

    // MARK: - Build Config

    private func buildConfig(from json: Any) throws -> TVBoxConfig {
        var allSpiders: [String] = []
        var allSites: [SourceConfig] = []
        var allParsers: [TVBoxConfig.ParserConfig] = []

        if let array = json as? [[String: Any]] {
            for sub in array { try parseSubConfig(sub, into: &allSpiders, sites: &allSites, parsers: &allParsers) }
        } else if let dict = json as? [String: Any] {
            try parseSubConfig(dict, into: &allSpiders, sites: &allSites, parsers: &allParsers)
        } else {
            throw ParserError.invalidFormat
        }

        var seen = Set<String>()
        allSites = allSites.filter { seen.insert($0.key).inserted }
        return TVBoxConfig(spiders: allSpiders, sites: allSites, parsers: allParsers)
    }

    private func parseSubConfig(_ dict: [String: Any],
                                 into spiders: inout [String],
                                 sites: inout [SourceConfig],
                                 parsers: inout [TVBoxConfig.ParserConfig]) {
        if let spiderValue = dict["spider"] {
            let strs: [String]
            if let s = spiderValue as? String { strs = s.components(separatedBy: ";").filter { !$0.isEmpty } }
            else if let a = spiderValue as? [String] { strs = a }
            else { strs = [] }
            spiders.append(contentsOf: strs)
        }

        if let sitesArray = dict["sites"] as? [[String: Any]] {
            for siteDict in sitesArray {
                guard let key = siteDict["key"] as? String else { continue }
                let config = SourceConfig(
                    key: key,
                    name: siteDict["name"] as? String ?? key,
                    type: extractType(from: siteDict["type"]),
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

    /// Extract type value from JSON - handles Int, String, and Optional wrapping
    private func extractType(from value: Any?) -> String {
        guard let value = value else { return "0" }
        if let intVal = value as? Int { return String(intVal) }
        if let strVal = value as? String { return strVal }
        return "0"
    }
}

enum ParserError: LocalizedError {
    case invalidURL, invalidFormat
    var errorDescription: String? {
        switch self {
        case .invalidURL: return "无效的配置URL"
        case .invalidFormat: return "无法解析的配置格式"
        }
    }
}
