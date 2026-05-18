import Foundation

struct TVBoxConfig: Codable {
    let spiders: [String]
    let sites: [SourceConfig]
    let parsers: [ParserConfig]

    struct ParserConfig: Codable {
        let name: String
        let url: String
        let type: String?

        enum CodingKeys: String, CodingKey {
            case name, url, type
        }
    }
}
