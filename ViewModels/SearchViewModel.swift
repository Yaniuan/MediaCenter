import Foundation
import Observation

@MainActor
@Observable
final class SearchViewModel {
    var query = ""
    var results: [MediaItem] = []
    var isSearching = false
    var errorMessage: String?

    private var searchTask: Task<Void, Never>?

    func search(with providers: [any ResourceProvider]) {
        searchTask?.cancel()

        guard !query.trimmingCharacters(in: .whitespaces).isEmpty else {
            results = []
            return
        }

        searchTask = Task {
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }

            isSearching = true
            errorMessage = nil

            var allResults: [MediaItem] = []
            var seen = Set<String>()

            await withTaskGroup(of: [MediaItem].self) { group in
                for provider in providers where provider.isHealthy {
                    let keyword = query
                    group.addTask {
                        (try? await provider.search(keyword: keyword, page: 1)) ?? []
                    }
                }
                for await items in group {
                    for item in items {
                        // Deduplicate by name (same show across different sources)
                        if seen.insert(item.name).inserted {
                            allResults.append(item)
                        }
                    }
                }
            }

            if !Task.isCancelled {
                results = allResults
                isSearching = false
            }
        }
    }
}
