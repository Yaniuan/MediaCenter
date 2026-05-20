import Foundation
import Observation

@MainActor
@Observable
final class DetailViewModel {
    var detail: MediaDetail?
    var isLoading = false
    var errorMessage: String?

    func loadDetail(id: String, sourceKey: String, showName: String = "", from providers: [any ResourceProvider]) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        // Try exact sourceKey match first
        let provider = providers.first(where: { $0.sourceKey == sourceKey })

        // Fallback: if exact match fails, try to find the show via search across any healthy provider
        if provider == nil {
            AppLogger.log("DetailViewModel: sourceKey \(sourceKey) not found in \(providers.count) providers")
            let searchTerm = showName.isEmpty ? id : showName
            // Try each provider: search by name, then load detail
            for prov in providers {
                guard let results = try? await prov.search(keyword: searchTerm, page: 1),
                      !results.isEmpty else { continue }
                guard let match = results.first(where: { $0.name == showName }) ?? results.first else { continue }
                AppLogger.log("DetailViewModel: fallback via \(prov.sourceName) id=\(match.id)")
                do {
                    var detail = try await prov.getDetail(id: match.id)
                    for i in 0..<detail.sources.count {
                        detail.sources[i].sourceKey = prov.sourceKey
                    }
                    self.detail = detail
                    return
                } catch {
                    AppLogger.log("DetailViewModel: fallback detail failed: \(error)")
                    // Continue to next provider
                }
            }
        }

        guard let provider = provider else {
            errorMessage = "未找到数据源（尝试了 \(providers.count) 个源）"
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
                .filter { $0.sourceKey != sourceKey }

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
