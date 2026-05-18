import Foundation

final class NetworkService: @unchecked Sendable {
    static let shared = NetworkService()

    private let session: URLSession
    private let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"
    private let timeout: TimeInterval = 10
    private let maxRetries = 2
    private let minRequestInterval: UInt64 = 1_000_000_000 // 1 second
    private let maxRequestInterval: UInt64 = 3_000_000_000 // 3 seconds
    private var lastRequestTime: Date = .distantPast
    private let lock = NSLock()

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout * 2
        config.httpAdditionalHeaders = ["User-Agent": userAgent]
        session = URLSession(configuration: config)
    }

    // MARK: - Rate Limiting

    private func applyRateLimit() async {
        lock.lock()
        let elapsed = Date().timeIntervalSince(lastRequestTime)
        let minInterval = TimeInterval(minRequestInterval) / 1_000_000_000
        if elapsed < minInterval {
            lock.unlock()
            let waitTime = UInt64.random(in: minRequestInterval...maxRequestInterval)
            try? await Task.sleep(nanoseconds: waitTime)
        } else {
            lock.unlock()
        }
        lock.lock()
        lastRequestTime = Date()
        lock.unlock()
    }

    // MARK: - Fetch Data

    func fetchData(from url: URL) async throws -> Data {
        await applyRateLimit()

        var lastError: Error?
        for attempt in 0...maxRetries {
            do {
                var request = URLRequest(url: url)
                request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
                request.timeoutInterval = timeout

                let (data, response) = try await session.data(for: request)

                guard let httpResponse = response as? HTTPURLResponse else {
                    throw NetworkError.invalidResponse
                }
                guard (200...299).contains(httpResponse.statusCode) else {
                    throw NetworkError.httpError(httpResponse.statusCode)
                }
                return data
            } catch {
                lastError = error
                if attempt < maxRetries {
                    let backoff = UInt64(pow(2.0, Double(attempt))) * 1_000_000_000
                    try? await Task.sleep(nanoseconds: backoff)
                }
            }
        }
        throw lastError ?? NetworkError.unknown
    }

    // MARK: - Ping

    func ping(url: URL) async -> Bool {
        do {
            var request = URLRequest(url: url)
            request.httpMethod = "HEAD"
            request.timeoutInterval = 5
            let (_, response) = try await session.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else { return false }
            return (200...299).contains(httpResponse.statusCode)
        } catch {
            return false
        }
    }

    // MARK: - JSON Request

    func request<T: Decodable>(url: URL) async throws -> T {
        let data = try await fetchData(from: url)
        return try JSONDecoder().decode(T.self, from: data)
    }
}

// MARK: - Errors

enum NetworkError: LocalizedError {
    case invalidResponse
    case httpError(Int)
    case unknown

    var errorDescription: String? {
        switch self {
        case .invalidResponse: return "无效的服务器响应"
        case .httpError(let code): return "HTTP错误: \(code)"
        case .unknown: return "未知网络错误"
        }
    }
}
