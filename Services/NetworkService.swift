import Foundation

/// URLSession delegate that:
/// 1. Trusts all server certificates (self-signed/broken SSL)
/// 2. Logs auth challenges for debugging
private final class InsecureDelegate: NSObject, URLSessionDelegate, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession,
                    didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        AppLogger.log("Auth challenge: \(challenge.protectionSpace.authenticationMethod) for \(challenge.protectionSpace.host)")
        if challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
           let trust = challenge.protectionSpace.serverTrust {
            completionHandler(.useCredential, URLCredential(trust: trust))
        } else {
            completionHandler(.performDefaultHandling, nil)
        }
    }

    func urlSession(_ session: URLSession,
                    task: URLSessionTask,
                    didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        AppLogger.log("Task auth challenge: \(challenge.protectionSpace.authenticationMethod) for \(challenge.protectionSpace.host)")
        if challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
           let trust = challenge.protectionSpace.serverTrust {
            completionHandler(.useCredential, URLCredential(trust: trust))
        } else {
            completionHandler(.performDefaultHandling, nil)
        }
    }
}

final class NetworkService: @unchecked Sendable {
    static let shared = NetworkService()

    private let insecureSession: URLSession
    private let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"
    private let timeout: TimeInterval = 10

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout * 2
        config.httpShouldSetCookies = false
        config.httpCookieAcceptPolicy = .never
        // Disable TLS minimum version requirement
        config.tlsMinimumSupportedProtocolVersion = .TLSv10
        insecureSession = URLSession(configuration: config, delegate: InsecureDelegate(), delegateQueue: nil)
    }

    func fetchData(from url: URL) async throws -> Data {
        AppLogger.log("HTTP GET \(url.absoluteString.prefix(100))")
        var request = URLRequest(url: url)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = timeout

        let (data, response) = try await insecureSession.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            AppLogger.log("HTTP ERROR: invalid response for \(url.absoluteString.prefix(60))")
            throw NetworkError.invalidResponse
        }
        guard (200...299).contains(httpResponse.statusCode) else {
            AppLogger.log("HTTP \(httpResponse.statusCode) for \(url.absoluteString.prefix(60))")
            throw NetworkError.httpError(httpResponse.statusCode)
        }
        AppLogger.log("HTTP 200 \(data.count) bytes from \(url.absoluteString.prefix(60))")
        return data
    }

    func ping(url: URL) async -> Bool {
        do {
            var request = URLRequest(url: url)
            request.httpMethod = "HEAD"
            request.timeoutInterval = 5
            let (_, response) = try await insecureSession.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else { return false }
            return (200...499).contains(httpResponse.statusCode)
        } catch { return false }
    }

    func probeContentType(for url: URL) async -> String? {
        var headRequest = URLRequest(url: url)
        headRequest.httpMethod = "HEAD"
        headRequest.timeoutInterval = 5
        headRequest.setValue(userAgent, forHTTPHeaderField: "User-Agent")

        if let contentType = await contentType(for: headRequest) {
            return contentType
        }

        var rangeRequest = URLRequest(url: url)
        rangeRequest.httpMethod = "GET"
        rangeRequest.timeoutInterval = 5
        rangeRequest.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        rangeRequest.setValue("bytes=0-1", forHTTPHeaderField: "Range")
        return await contentType(for: rangeRequest)
    }

    func request<T: Decodable>(url: URL) async throws -> T {
        let data = try await fetchData(from: url)
        return try JSONDecoder().decode(T.self, from: data)
    }

    private func contentType(for request: URLRequest) async -> String? {
        do {
            let (_, response) = try await insecureSession.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else { return nil }
            return httpResponse.value(forHTTPHeaderField: "Content-Type")?.lowercased()
        } catch {
            return nil
        }
    }
}

enum NetworkError: LocalizedError {
    case invalidResponse, httpError(Int)
    var errorDescription: String? {
        switch self {
        case .invalidResponse: return "无效响应"
        case .httpError(let c): return "HTTP \(c)"
        }
    }
}
