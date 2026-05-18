import Foundation

struct SourceConfig: Identifiable, Codable, Hashable {
    let id = UUID()
    let key: String
    let name: String
    let type: String
    let api: String
    let searchable: String?
    let quickSearch: String?
    let jar: String?
    let ext: String?
    let categories: String?

    enum CodingKeys: String, CodingKey {
        case key, name, type, api, searchable, quickSearch, jar, ext, categories
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(key)
    }

    static func == (lhs: SourceConfig, rhs: SourceConfig) -> Bool {
        lhs.key == rhs.key
    }
}
