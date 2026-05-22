import Foundation

// Persistence snapshot models use MediaPlatform as a Codable payload, so the
// conformance lives here with the rest of the browser-session data contract.
extension MediaPlatform: Codable {
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let rawValue = try container.decode(String.self)
        guard let platform = MediaPlatform(rawValue: rawValue) else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Invalid media platform raw value: \(rawValue)"
            )
        }
        self = platform
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

struct BrowserBookmark: Identifiable, Codable, Equatable {
    let id: UUID
    let platform: MediaPlatform
    var title: String
    let url: URL
    let createdAt: Date
}

struct PersistedBrowserTab: Identifiable, Codable, Equatable {
    let id: UUID
    let platform: MediaPlatform
    var title: String
    var currentURL: URL
    var historyURLs: [URL]
    var currentHistoryIndex: Int
    var isPinned: Bool
    var isTitleManuallyEdited: Bool
}

struct PersistedPlatformSession: Codable, Equatable {
    let platform: MediaPlatform
    var tabs: [PersistedBrowserTab]
    var activeTabID: UUID?
}

struct BrowserSessionSnapshot: Codable, Equatable {
    var platformSessions: [PersistedPlatformSession]
    var bookmarks: [BrowserBookmark]
    var lastSelectedPlatform: MediaPlatform?
}
