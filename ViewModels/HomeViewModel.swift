import Foundation
import Observation

@MainActor
@Observable
final class HomeViewModel {
    var categories: [Category] = []
    var isLoading = false
    var errorMessage: String?

    func loadHomeData(providers: [any ResourceProvider]) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        var allCategories: [Category] = []

        await withTaskGroup(of: [Category].self) { group in
            for provider in providers where provider.isHealthy {
                group.addTask {
                    (try? await provider.getHomeData()) ?? []
                }
            }
            for await cats in group {
                allCategories.append(contentsOf: cats)
            }
        }

        var merged: [String: [MediaItem]] = [:]
        for cat in allCategories {
            var existing = merged[cat.name] ?? []
            existing.append(contentsOf: cat.items)
            merged[cat.name] = existing
        }

        categories = merged.map { Category(name: $0.key, items: $0.value) }
            .sorted { $0.name < $1.name }
    }
}
