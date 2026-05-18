import Foundation

final class CacheService: @unchecked Sendable {
    static let shared = CacheService()

    private let imageCache = NSCache<NSURL, NSData>()
    private let diskCacheURL: URL

    private init() {
        imageCache.countLimit = 200
        imageCache.totalCostLimit = 100 * 1024 * 1024 // 100 MB

        let paths = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)
        diskCacheURL = paths[0].appendingPathComponent("MediaCenter/ImageCache", isDirectory: true)
        try? FileManager.default.createDirectory(at: diskCacheURL, withIntermediateDirectories: true)
    }

    // MARK: - Image Cache

    func cachedImage(for url: URL) -> Data? {
        let nsURL = url as NSURL

        // Check memory cache first
        if let data = imageCache.object(forKey: nsURL) {
            return data as Data
        }

        // Check disk cache
        let diskURL = cacheFilePath(for: url)
        if let data = try? Data(contentsOf: diskURL) {
            imageCache.setObject(data as NSData, forKey: nsURL)
            return data
        }

        return nil
    }

    func cacheImage(_ data: Data, for url: URL) {
        let nsURL = url as NSURL
        imageCache.setObject(data as NSData, forKey: nsURL)

        let diskURL = cacheFilePath(for: url)
        try? data.write(to: diskURL)
    }

    // MARK: - Helpers

    private func cacheFilePath(for url: URL) -> URL {
        let fileName = url.absoluteString
            .replacingOccurrences(of: "://", with: "_")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "?", with: "_")
            .replacingOccurrences(of: "&", with: "_")
        return diskCacheURL.appendingPathComponent(fileName)
    }

    func clearDiskCache() {
        try? FileManager.default.removeItem(at: diskCacheURL)
        try? FileManager.default.createDirectory(at: diskCacheURL, withIntermediateDirectories: true)
        imageCache.removeAllObjects()
    }
}
