import Foundation

struct PlaySource: Identifiable, Codable, Hashable {
    let id = UUID()
    let name: String
    var sourceKey: String?
    let episodes: [Episode]

    enum CodingKeys: String, CodingKey {
        case name, episodes, sourceKey
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(name)
    }
}
