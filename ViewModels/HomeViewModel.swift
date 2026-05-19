import Foundation
import Observation

@MainActor
@Observable
final class HomeViewModel {
    var categories: [Category] = []
    var isLoading = false
    var errorMessage: String?
    var successCount = 0
    var failCount = 0
    private var loadID = UUID()

    /// Max concurrent provider requests to avoid overwhelming servers
    private static let maxConcurrency = 5

    func loadHomeData(providers: [any ResourceProvider]) async {
        // Show cached data immediately if available
        if categories.isEmpty, let cached = loadCachedCategories() {
            categories = cached
        }
        let myLoadID = UUID(); loadID = myLoadID
        AppLogger.log("HomeViewModel.loadHomeData: \(providers.count) providers")
        guard !providers.isEmpty else {
            guard loadID == myLoadID else { return }
            errorMessage = "暂无可用数据源"
            AppLogger.log("HomeViewModel: no providers!")
            return
        }

        guard loadID == myLoadID else { return }
        isLoading = true; errorMessage = nil
        successCount = 0; failCount = 0
        defer { isLoading = false }

        var allCategories: [Category] = []
        var errors: [String] = []

        // Batch providers to limit concurrency
        let batches = providers.chunked(into: Self.maxConcurrency)
        for batch in batches {
            guard loadID == myLoadID else {
                AppLogger.log("HomeViewModel: stale load discarded mid-batch")
                return
            }

            await withTaskGroup(of: (String, [Category], String?).self) { group in
                for provider in batch {
                    let name = provider.sourceName
                    AppLogger.log("  Task add: \(name)")
                    group.addTask {
                        do {
                            let cats = try await provider.getHomeData()
                            return (name, cats, nil)
                        } catch {
                            return (name, [], "\(name): \(error.localizedDescription)")
                        }
                    }
                }

                for await (name, cats, error) in group {
                    guard loadID == myLoadID else { return }
                    if let error = error {
                        AppLogger.log("  ❌ \(name): \(error)")
                        errors.append(error)
                        failCount += 1
                    } else {
                        AppLogger.log("  ✅ \(name): \(cats.count) categories, \(cats.reduce(0) { $0 + $1.items.count }) items")
                        allCategories.append(contentsOf: cats)
                        successCount += 1
                    }
                }
            }
        }

        guard loadID == myLoadID else {
            AppLogger.log("HomeViewModel: stale load discarded")
            return
        }
        AppLogger.log("HomeViewModel result: success=\(successCount) fail=\(failCount) totalCats=\(allCategories.count)")

        if allCategories.isEmpty {
            if !categories.isEmpty {
                AppLogger.log("HomeViewModel: keeping \(categories.count) existing categories")
                return
            }
            errorMessage = errors.isEmpty ? "所有源返回空" : errors.prefix(3).joined(separator: "\n")
            return
        }

        var merged: [String: [MediaItem]] = [:]
        for cat in allCategories { merged[cat.name, default: []].append(contentsOf: cat.items) }
        // Deduplicate items by name within each category
        categories = merged.map { catName, items in
            var seen = Set<String>()
            let unique = items.filter { seen.insert($0.name).inserted }
            return Category(name: catName, items: unique)
        }.sorted { $0.name < $1.name }
        errorMessage = nil
        saveCachedCategories(categories)
        AppLogger.log("HomeViewModel done: \(categories.count) merged categories")
    }

    // MARK: - Cache

    private let cacheKey = "home_categories_cache"
    private let cacheTimestampKey = "home_cache_timestamp"

    private func loadCachedCategories() -> [Category]? {
        guard let data = UserDefaults.standard.data(forKey: cacheKey),
              let decoded = try? JSONDecoder().decode([Category].self, from: data) else { return nil }
        AppLogger.log("HomeViewModel: loaded \(decoded.count) cached categories")
        return decoded
    }

    private func saveCachedCategories(_ cats: [Category]) {
        guard let data = try? JSONEncoder().encode(cats) else { return }
        UserDefaults.standard.set(data, forKey: cacheKey)
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: cacheTimestampKey)
    }
}

// MARK: - Array chunking helper
extension Array {
    func chunked(into size: Int) -> [[Element]] {
        stride(from: 0, to: count, by: size).map {
            Array(self[$0..<Swift.min($0 + size, count)])
        }
    }
}
