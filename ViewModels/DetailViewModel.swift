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
            detail = try await provider.getDetail(id: id)
        } catch {
            errorMessage = "加载详情失败: \(error.localizedDescription)"
        }
    }
}
