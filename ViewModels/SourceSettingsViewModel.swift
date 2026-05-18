import Foundation
import Observation

@MainActor
@Observable
final class SourceSettingsViewModel {
    var sourceURLInput = ""
    var isChecking = false
    var errorMessage: String?

    func addSource(to manager: SourceManager) async {
        guard !sourceURLInput.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        let url = sourceURLInput.trimmingCharacters(in: .whitespaces)
        sourceURLInput = ""
        await manager.addSource(url: url)
    }

    func checkHealth(of manager: SourceManager) async {
        isChecking = true
        defer { isChecking = false }
        await manager.healthCheck()
    }

    func removeProvider(key: String, from manager: SourceManager) {
        manager.removeProvider(key: key)
    }
}
