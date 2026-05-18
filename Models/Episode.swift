import Foundation

struct Episode: Identifiable, Codable, Hashable {
    let id = UUID()
    let name: String
    let url: String

    enum CodingKeys: String, CodingKey {
        case name, url
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(name)
        hasher.combine(url)
    }
}
