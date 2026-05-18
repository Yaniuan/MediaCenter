import Foundation

actor TVBoxConfigParser {
    private let networkService = NetworkService.shared

    func parseConfig(from urlString: String) async throws -> TVBoxConfig {
        let url: URL
        if urlString.hasPrefix("http") {
            guard let u = URL(string: urlString) else { throw ParserError.invalidURL }
            url = u
        } else {
            url = URL(fileURLWithPath: urlString)
        }

        let data: Data
        if url.isFileURL {
            data = try Data(contentsOf: url)
        } else {
            data = try await networkService.fetchData(from: url)
        }

        let rawString = String(data: data, encoding: .utf8) ?? ""

        // Try strategies: strict -> lenient
        let sanitized = sanitizeJSON(rawString)
        guard let cleanData = sanitized.data(using: .utf8) else {
            throw ParserError.invalidFormat
        }

        // Final parse attempt
        guard let json = try? JSONSerialization.jsonObject(with: cleanData) else {
            throw ParserError.invalidFormat
        }

        return try buildConfig(from: json)
    }

    // MARK: - Sanitization

    private func sanitizeJSON(_ text: String) -> String {
        // Step 1: Remove pure-comment lines (starting with //)
        var lines = text.components(separatedBy: "\n")
        lines = lines.filter { line in
            let t = line.trimmingCharacters(in: .whitespaces)
            return !t.hasPrefix("//")
        }

        // Step 2: For remaining lines, remove // comments but NOT https://
        lines = lines.map { line in
            // Find // that is NOT preceded by :
            guard let range = findCommentRange(in: line) else { return line }
            return String(line[..<range.lowerBound])
        }

        var result = lines.joined(separator: "\n")

        // Step 3: Escape control characters inside JSON strings
        result = escapeControlCharsInStrings(result)

        return result
    }

    /// Find the start of a // comment, ensuring it's not part of ://
    private func findCommentRange(in line: String) -> Range<String.Index>? {
        var inString = false
        var escaped = false
        var prevChar: Character = "\0"

        for i in line.indices {
            let c = line[i]
            defer { prevChar = c }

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

    /// Escape control characters inside JSON string values
    private func escapeControlCharsInStrings(_ text: String) -> String {
        var result = ""
        var inString = false
        var escaped = false

        for c in text {
            if escaped { result.append(c); escaped = false; continue }
            if c == "\\" && inString { result.append(c); escaped = true; continue }
            if c == "\"" { inString.toggle(); result.append(c); continue }

            if inString {
                let code = c.asciiValue ?? 0
                if code > 0 && code < 0x20 && c != "\t" && c != "\r" && c != "\n" {
                    result.append(String(format: "\\u%04x", code))
                    continue
                }
            }
            result.append(c)
        }
        return result
    }

    // MARK: - Build config

    private func buildConfig(from json: Any) throws -> TVBoxConfig {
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
            } else { spiderStrings = [] }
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
    case invalidURL, invalidFormat
    var errorDescription: String? {
        switch self {
        case .invalidURL: return "无效的配置URL"
        case .invalidFormat: return "无法解析的配置格式"
        }
    }
}
