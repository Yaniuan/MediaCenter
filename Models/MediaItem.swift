import Foundation

struct MediaItem: Identifiable, Codable, Hashable {
    let id: String
    let name: String
    let cover: String
    let year: String?
    let area: String?
    let type: String?
    let sourceKey: String
    let remarks: String?

    enum CodingKeys: String, CodingKey {
        case id = "vod_id"
        case name = "vod_name"
        case cover = "vod_pic"
        case year = "vod_year"
        case area = "vod_area"
        case type = "vod_type"
        case sourceKey
        case remarks = "vod_remarks"
    }

    init(id: String, name: String, cover: String, year: String? = nil,
         area: String? = nil, type: String? = nil, sourceKey: String = "",
         remarks: String? = nil) {
        self.id = id
        self.name = name
        self.cover = cover
        self.year = year
        self.area = area
        self.type = type
        self.sourceKey = sourceKey
        self.remarks = remarks
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
        hasher.combine(sourceKey)
    }

    static func == (lhs: MediaItem, rhs: MediaItem) -> Bool {
        lhs.id == rhs.id && lhs.sourceKey == rhs.sourceKey
    }
}
