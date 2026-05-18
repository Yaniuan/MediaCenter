import Foundation
import SwiftSoup

struct HTMLParser {
    static func parse(_ html: String, selector: String) throws -> [Element] {
        let document = try SwiftSoup.parse(html)
        return try document.select(selector).array()
    }

    static func parseDocument(_ html: String) throws -> Document {
        return try SwiftSoup.parse(html)
    }
}
