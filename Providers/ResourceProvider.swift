import Foundation

// MARK: - Source Type

enum SourceType: String, Codable {
    case direct = "0"
    case jar = "3"
}

// MARK: - Parsed Play URL

struct ParsedPlayURL {
    let sources: [PlaySource]
}

// MARK: - Resource Provider Protocol

protocol ResourceProvider: AnyObject, Identifiable {
    var sourceKey: String { get }
    var sourceName: String { get }
    var sourceType: SourceType { get }
    var isHealthy: Bool { get set }
    var baseURL: String { get }
    var parserURL: String? { get set }

    func search(keyword: String, page: Int) async throws -> [MediaItem]
    func getHomeData() async throws -> [Category]
    func getCategories() async throws -> [Category]
    func getDetail(id: String) async throws -> MediaDetail
    func getPlayUrl(episode: Episode) async throws -> String
    func ping() async -> Bool
}

extension ResourceProvider {
    var id: String { sourceKey }
}
