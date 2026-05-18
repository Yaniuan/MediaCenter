import Foundation

struct SubtitleTrack: Identifiable, Equatable {
    let id: Int
    let name: String
    let isEmbedded: Bool
    let language: String?
}

enum SubtitlePosition: String, CaseIterable, Codable {
    case bottom = "底部"
    case middle = "中部"
    case top = "顶部"
}
