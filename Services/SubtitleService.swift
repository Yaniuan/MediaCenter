import Foundation

actor SubtitleService {
    static let shared = SubtitleService()

    private let baseURL = "https://api.opensubtitles.com/api/v1"
    private let networkService = NetworkService.shared

    private var apiKey: String {
        UserDefaults.standard.string(forKey: "opensubtitles_api_key") ?? ""
    }

    private var subtitlesDir: URL {
        let paths = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
        let dir = paths[0].appendingPathComponent("MediaCenter/Subtitles", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    // MARK: - Search Subtitles

    func searchSubtitles(name: String, year: String? = nil, language: String = "zh") async throws -> [SubtitleEntry] {
        guard !apiKey.isEmpty else {
            throw SubtitleError.noAPIKey
        }

        var components = URLComponents(string: "\(baseURL)/subtitles")!
        var queryItems = [
            URLQueryItem(name: "query", value: name),
            URLQueryItem(name: "languages", value: language)
        ]
        if let year = year {
            queryItems.append(URLQueryItem(name: "year", value: year))
        }
        components.queryItems = queryItems

        guard let url = components.url else {
            throw SubtitleError.invalidURL
        }

        var request = URLRequest(url: url)
        request.setValue(apiKey, forHTTPHeaderField: "Api-Key")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let data = try await performRequest(request)
        let response = try JSONDecoder().decode(OpenSubtitlesResponse.self, from: data)

        return response.data.map { entry in
            SubtitleEntry(
                id: entry.id,
                fileName: entry.attributes.release + "." + entry.attributes.language + ".srt",
                language: entry.attributes.language,
                downloadCount: entry.attributes.downloadCount,
                rating: Double(entry.attributes.ratings) / 2.0,
                downloadURL: URL(string: entry.attributes.url ?? "") ?? URL(fileURLWithPath: ""),
                format: "srt"
            )
        }
    }

    // MARK: - Download Subtitle

    func downloadSubtitle(_ entry: SubtitleEntry) async throws -> URL {
        guard !apiKey.isEmpty else { throw SubtitleError.noAPIKey }

        // Download endpoint
        let downloadURL = URL(string: "\(baseURL)/download")!
        var request = URLRequest(url: downloadURL)
        request.httpMethod = "POST"
        request.setValue(apiKey, forHTTPHeaderField: "Api-Key")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body: [String: Any] = ["file_id": Int(entry.id) ?? 0]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let data = try await performRequest(request)
        let response = try JSONDecoder().decode(OpenSubtitlesDownloadResponse.self, from: data)

        guard let link = URL(string: response.link) else {
            throw SubtitleError.downloadFailed
        }

        // Download the actual subtitle file
        let subtitleData = try await networkService.fetchData(from: link)

        let fileURL = subtitlesDir.appendingPathComponent(entry.fileName)
        try subtitleData.write(to: fileURL)
        return fileURL
    }

    // MARK: - Helpers

    private func performRequest(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw SubtitleError.networkError
        }
        guard (200...299).contains(httpResponse.statusCode) else {
            if httpResponse.statusCode == 401 {
                throw SubtitleError.invalidAPIKey
            }
            throw SubtitleError.httpError(httpResponse.statusCode)
        }
        return data
    }
}

// MARK: - OpenSubtitles API Response Types

private struct OpenSubtitlesResponse: Codable {
    let data: [OpenSubtitlesData]
}

private struct OpenSubtitlesData: Codable {
    let id: String
    let attributes: OpenSubtitlesAttributes
}

private struct OpenSubtitlesAttributes: Codable {
    let release: String
    let language: String
    let downloadCount: Int
    let ratings: Double
    let url: String?

    enum CodingKeys: String, CodingKey {
        case release, language
        case downloadCount = "download_count"
        case ratings, url
    }
}

private struct OpenSubtitlesDownloadResponse: Codable {
    let link: String
}

// MARK: - Errors

enum SubtitleError: LocalizedError {
    case noAPIKey
    case invalidAPIKey
    case invalidURL
    case downloadFailed
    case networkError
    case httpError(Int)

    var errorDescription: String? {
        switch self {
        case .noAPIKey: return "请先在设置中配置 OpenSubtitles API Key"
        case .invalidAPIKey: return "API Key 无效"
        case .invalidURL: return "无效的字幕下载地址"
        case .downloadFailed: return "字幕下载失败"
        case .networkError: return "网络错误"
        case .httpError(let code): return "服务器错误: \(code)"
        }
    }
}
