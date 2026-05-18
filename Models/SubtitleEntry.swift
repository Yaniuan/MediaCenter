import Foundation

struct SubtitleEntry: Identifiable, Codable {
    let id: String
    let fileName: String
    let language: String
    let downloadCount: Int
    let rating: Double
    let downloadURL: URL
    let format: String

    enum CodingKeys: String, CodingKey {
        case id
        case fileName = "file_name"
        case language
        case downloadCount = "download_count"
        case rating
        case downloadURL = "url"
        case format
    }
}
