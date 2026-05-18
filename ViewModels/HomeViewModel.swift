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

    func loadHomeData(providers: [any ResourceProvider]) async {
        guard !providers.isEmpty else {
            errorMessage = "暂无可用数据源，请前往「源管理」添加"
            return
        }

        isLoading = true
        errorMessage = nil
        successCount = 0
        failCount = 0
        defer { isLoading = false }

        var allCategories: [Category] = []
        var errors: [String] = []

        // Use task group for concurrent requests (max ~15 providers now)
        await withTaskGroup(of: (String, [Category], String?).self) { group in
            for provider in providers {
                let name = provider.sourceName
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
                if let error = error {
                    errors.append(error)
                    failCount += 1
                } else if !cats.isEmpty {
                    allCategories.append(contentsOf: cats)
                    successCount += 1
                }
            }
        }

        if allCategories.isEmpty {
            if !errors.isEmpty {
                errorMessage = errors.prefix(3).joined(separator: "\n")
            } else {
                errorMessage = "所有数据源返回内容为空"
            }
            return
        }

        // Merge same-named categories across providers
        var merged: [String: [MediaItem]] = [:]
        for cat in allCategories {
            merged[cat.name, default: []].append(contentsOf: cat.items)
        }

        categories = merged.map { Category(name: $0.key, items: $0.value) }
            .sorted { $0.name < $1.name }
    }
}
