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

            // Try a few other providers for the same show (parallel, max 5)
            let showName = detail.name
            let otherProviders = providers
                .filter { $0.sourceKey != sourceKey && $0.isHealthy }
                .prefix(5)

            await withTaskGroup(of: (String, [PlaySource])?.self) { group in
                for otherProvider in otherProviders {
                    let prov = otherProvider
                    group.addTask {
                        guard let matches = try? await prov.search(keyword: showName, page: 1),
                              !matches.isEmpty else { return nil }
                        let bestMatch = matches.first(where: { $0.name == showName }) ?? matches.first
                        guard let match = bestMatch,
                              let otherDetail = try? await prov.getDetail(id: match.id) else { return nil }
                        var sources: [PlaySource] = []
                        for var src in otherDetail.sources {
                            src.sourceKey = prov.sourceKey
                            let renamed = PlaySource(name: "[\(prov.sourceName)] \(src.name)", sourceKey: prov.sourceKey, episodes: src.episodes)
                            sources.append(renamed)
                        }
                        return (prov.sourceName, sources)
                    }
                }
                for await result in group {
                    guard let (_, sources) = result else { continue }
                    detail.sources.append(contentsOf: sources)
                }
            }

            self.detail = detail
        } catch {
            errorMessage = "加载详情失败: \(error.localizedDescription)"
        }
    }
}
