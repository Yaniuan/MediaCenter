import Foundation

enum DoubanService {

    private static let apiKey = "0ab215a8b1977939201640fa14c66bab"

    static func fetchTodayMovie() async throws -> DoubanMovie {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let dateStr = formatter.string(from: Date())

        // Build URL manually to match JS encodeURIComponent behavior
        let sigEncoded = "tuOyn%2B2uZDBFGAFBLklc2GkuQk4%3D"
        let urlStr = "https://frodo.douban.com/api/v2/calendar/today?apikey=\(apiKey)&date=\(dateStr)&_sig=\(sigEncoded)&_ts=1610703479"

        guard let url = URL(string: urlStr) else {
            throw DoubanError.invalidURL
        }

        var request = URLRequest(url: url)
        request.setValue("api-client/0.1.3 com.douban.frodo/8.0.0", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let http = response as? HTTPURLResponse else {
            throw DoubanError.networkError
        }

        guard http.statusCode == 200 else {
            let body = String(data: data, encoding: .utf8) ?? ""
            print("Douban API error: HTTP \(http.statusCode) body: \(body.prefix(200))")
            throw DoubanError.httpError(http.statusCode)
        }

        let decoder = JSONDecoder()
        let raw: DoubanResponse
        do {
            raw = try decoder.decode(DoubanResponse.self, from: data)
        } catch {
            print("Douban decode error: \(error)")
            if let body = String(data: data, encoding: .utf8) {
                print("Response body: \(body.prefix(300))")
            }
            throw DoubanError.parseError(error.localizedDescription)
        }

        return DoubanMovie(
            id: raw.subject.id,
            title: raw.subject.title,
            poster: raw.comment?.poster ?? raw.subject.pic.large,
            rating: raw.subject.rating.value,
            starCount: raw.subject.rating.star_count,
            genres: raw.subject.genres,
            pubdate: raw.subject.pubdate ?? [],
            directors: raw.subject.directors?.map(\.name) ?? [],
            actors: raw.subject.actors?.map(\.name) ?? [],
            url: raw.subject.url,
            cardSubtitle: raw.subject.card_subtitle
        )
    }
}

// MARK: - Raw API response

private struct DoubanResponse: Codable {
    let subject: RawSubject
    let comment: RawComment?
}

private struct RawSubject: Codable {
    let id: String
    let title: String
    let url: String
    let genres: [String]
    let pubdate: [String]?
    let card_subtitle: String
    let rating: RawRating
    let pic: RawPic
    let directors: [RawPerson]?
    let actors: [RawPerson]?
}

private struct RawRating: Codable {
    let value: Double
    let star_count: Double
}

private struct RawPic: Codable {
    let large: String
}

private struct RawPerson: Codable {
    let name: String
}

private struct RawComment: Codable {
    let poster: String
}

// MARK: - Error

enum DoubanError: LocalizedError {
    case invalidURL
    case networkError
    case httpError(Int)
    case parseError(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL: "无效的豆瓣 API 地址"
        case .networkError: "网络请求失败"
        case .httpError(let code): "豆瓣 API 返回 \(code)"
        case .parseError(let msg): "数据解析失败: \(msg)"
        }
    }
}
