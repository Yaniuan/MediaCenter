import Foundation

struct PlaySource: Identifiable, Codable, Hashable {
    let id = UUID()
    let name: String
    let episodes: [Episode]

    enum CodingKeys: String, CodingKey {
        case name, episodes
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(name)
    }
}
