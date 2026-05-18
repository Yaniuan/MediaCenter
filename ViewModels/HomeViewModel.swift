import Foundation
import Observation

@MainActor
@Observable
final class HomeViewModel {
    var categories: [Category] = []
    var isLoading = false
    var errorMessage: String?

    func loadHomeData(providers: [any ResourceProvider]) async {
        guard !providers.isEmpty else {
            errorMessage = "暂无可用数据源，请前往「源管理」添加"
            return
        }

        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        var allCategories: [Category] = []
        var loadErrors: [String] = []

        await withTaskGroup(of: (String, [Category], Error?).self) { group in
            for provider in providers where provider.isHealthy {
                let name = provider.sourceName
                group.addTask {
                    do {
                        let cats = try await provider.getHomeData()
                        return (name, cats, nil)
                    } catch {
                        return (name, [], error)
                    }
                }
            }
            for await (name, cats, error) in group {
                if let error = error {
                    loadErrors.append("\(name): \(error.localizedDescription)")
                }
                allCategories.append(contentsOf: cats)
            }
        }

        if allCategories.isEmpty {
            if !loadErrors.isEmpty {
                errorMessage = loadErrors.prefix(3).joined(separator: "\n")
            } else {
                errorMessage = "数据源返回内容为空，请尝试添加其他源"
            }
            return
        }

        // Merge categories with same name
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
