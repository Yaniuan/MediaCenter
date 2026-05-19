import Foundation
import Observation

@MainActor
@Observable
final class DetailViewModel {
    var detail: MediaDetail?
    var isLoading = false
    var errorMessage: String?

    func loadDetail(id: String, sourceKey: String, from providers: [any ResourceProvider]) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        guard let provider = providers.first(where: { $0.sourceKey == sourceKey }) else {
            errorMessage = "未找到数据源"
            return
        }

        do {
            var detail = try await provider.getDetail(id: id)

            // Mark primary source episodes
            for i in 0..<detail.sources.count {
                detail.sources[i].sourceKey = sourceKey
            }

            // Try other providers for the same show
            let showName = detail.name
            for otherProvider in providers where otherProvider.sourceKey != sourceKey && otherProvider.isHealthy {
                guard let matches = try? await otherProvider.search(keyword: showName, page: 1),
                      !matches.isEmpty else { continue }
                // Find the best match
                let bestMatch: MediaItem?
                if let exact = matches.first(where: { $0.name == showName }) {
                    bestMatch = exact
                } else {
                    bestMatch = matches.first
                }
                guard let match = bestMatch else { continue }
                guard let otherDetail = try? await otherProvider.getDetail(id: match.id) else { continue }
                for var src in otherDetail.sources {
                    // Prefix source name with provider name
                    let prefixedName = "[\(otherProvider.sourceName)] \(src.name)"
                    src.sourceKey = otherProvider.sourceKey
                    let renamed = PlaySource(name: prefixedName, sourceKey: otherProvider.sourceKey, episodes: src.episodes)
                    detail.sources.append(renamed)
                }
            }

            self.detail = detail
        } catch {
            errorMessage = "加载详情失败: \(error.localizedDescription)"
        }
    }
}
