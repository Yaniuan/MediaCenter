import Foundation

enum AppConstants {
    static let appName = "MediaCenter"
    static let appSupportName = "MediaCenter"
    static let defaultSourceURL = "http://www.饭太硬.com/tv"
    static let openSubtitlesBaseURL = "https://api.opensubtitles.com/api/v1"
    static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"
    static let searchDebounceNanoseconds: UInt64 = 300_000_000
    static let requestTimeout: TimeInterval = 10
}
