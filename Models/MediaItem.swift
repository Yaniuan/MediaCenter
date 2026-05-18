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
        case typeName = "type_name"
        case sourceKey
        case remarks = "vod_remarks"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        // cover may be missing in list API responses
        cover = (try? container.decode(String.self, forKey: .cover)) ?? ""
        year = try container.decodeIfPresent(String.self, forKey: .year)
        area = try container.decodeIfPresent(String.self, forKey: .area)
        type = try container.decodeIfPresent(String.self, forKey: .type)
            ?? container.decodeIfPresent(String.self, forKey: .typeName)
        sourceKey = try container.decodeIfPresent(String.self, forKey: .sourceKey) ?? ""
        remarks = try container.decodeIfPresent(String.self, forKey: .remarks)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(cover, forKey: .cover)
        try container.encodeIfPresent(year, forKey: .year)
        try container.encodeIfPresent(area, forKey: .area)
        try container.encodeIfPresent(type, forKey: .type)
        try container.encode(sourceKey, forKey: .sourceKey)
        try container.encodeIfPresent(remarks, forKey: .remarks)
    }

    init(id: String, name: String, cover: String = "", year: String? = nil,
         area: String? = nil, type: String? = nil, sourceKey: String = "",
         remarks: String? = nil) {
        self.id = id; self.name = name; self.cover = cover
        self.year = year; self.area = area; self.type = type
        self.sourceKey = sourceKey; self.remarks = remarks
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id); hasher.combine(sourceKey)
    }

    static func == (lhs: MediaItem, rhs: MediaItem) -> Bool {
        lhs.id == rhs.id && lhs.sourceKey == rhs.sourceKey
    }
}
