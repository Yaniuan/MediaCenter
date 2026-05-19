import Foundation

struct MediaDetail: Codable {
    let name: String
    let cover: String
    let description: String
    let year: String?
    let episodes: [Episode]
    var sources: [PlaySource]

    enum CodingKeys: String, CodingKey {
        case name = "vod_name"
        case cover = "vod_pic"
        case description = "vod_content"
        case year = "vod_year"
        case episodes
        case sources
    }
}
