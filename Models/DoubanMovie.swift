import Foundation

struct DoubanMovie: Codable {
    let id: String
    let title: String
    let poster: String
    let rating: Double
    let starCount: Double
    let genres: [String]
    let pubdate: [String]
    let directors: [String]
    let actors: [String]
    let url: String
    let cardSubtitle: String

    var starRating: String {
        let full = Int(starCount.rounded(.down))
        let empty = 5 - full
        return String(repeating: "★", count: full) + String(repeating: "☆", count: empty)
    }

    var year: String {
        String(pubdate.first?.prefix(4) ?? "")
    }

    var posterURL: URL? {
        URL(string: poster.replacingOccurrences(of: ".webp", with: ".png"))
    }

    var doubanURL: URL? {
        URL(string: url)
    }
}
