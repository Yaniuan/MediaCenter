import Foundation

struct Category: Identifiable, Codable {
    let id = UUID()
    let name: String
    let items: [MediaItem]

    enum CodingKeys: String, CodingKey {
        case name = "type_name"
        case items
    }
}
