import Foundation

enum GitHubService {

    private static let repo = "YikR/MediaCenter"
    private static let apiBase = "https://api.github.com/repos/\(repo)/releases"

    /// 获取 Releases 列表，映射为 Message
    static func fetchReleases() async throws -> [Message] {
        guard let token = Secrets.gitHubToken else {
            throw GitHubError.noToken
        }

        guard let url = URL(string: "\(apiBase)?per_page=20") else {
            throw GitHubError.invalidURL
        }

        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let http = response as? HTTPURLResponse else {
            throw GitHubError.networkError
        }

        switch http.statusCode {
        case 200: break
        case 401: throw GitHubError.unauthorized
        case 403: throw GitHubError.forbidden
        case 404: throw GitHubError.notFound
        default: throw GitHubError.httpError(http.statusCode)
        }

        let releases = try JSONDecoder().decode([GitHubRelease].self, from: data)
        return releases.map { $0.toMessage() }
    }
}

// MARK: - API Response Model

private struct GitHubRelease: Codable {
    let id: Int
    let name: String
    let body: String?
    let published_at: String

    func toMessage() -> Message {
        let formatter = ISO8601DateFormatter()
        let date = formatter.date(from: published_at) ?? Date()
        return Message(
            id: "gh-\(id)",
            title: name,
            content: body ?? "无更新说明",
            timestamp: date,
            isRead: false,
            type: .release
        )
    }
}

// MARK: - Errors

enum GitHubError: LocalizedError {
    case noToken
    case invalidURL
    case networkError
    case unauthorized
    case forbidden
    case notFound
    case httpError(Int)

    var errorDescription: String? {
        switch self {
        case .noToken: "未配置 GitHub Token"
        case .invalidURL: "无效的 API 地址"
        case .networkError: "网络请求失败"
        case .unauthorized: "Token 无效或已过期"
        case .forbidden: "Token 无 repo 权限"
        case .notFound: "仓库不存在"
        case .httpError(let code): "HTTP \(code)"
        }
    }
}
