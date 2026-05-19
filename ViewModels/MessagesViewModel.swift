import Foundation
import Observation

@MainActor
@Observable
final class MessagesViewModel {
    var messages: [Message] = []
    var isSyncing = false
    var syncError: String?
    var doubanMovie: DoubanMovie?
    var isFetchingDouban = false
    var doubanError: String?

    var unreadCount: Int {
        messages.filter { !$0.isRead }.count
    }

    var pinnedMessage: Message {
        Message(
            id: "pinned-douban",
            title: "📽️ 豆瓣每日推荐",
            content: "点击查看今日豆瓣电影推荐",
            timestamp: Date(),
            isRead: false,
            type: .pinned
        )
    }

    private var readIDs: Set<String> = []

    init() {
        readIDs = Set(UserDefaults.standard.stringArray(forKey: "readMessageIDs") ?? [])
        loadMockData()
    }

    // MARK: - Actions

    func markAsRead(_ message: Message) {
        guard let index = messages.firstIndex(where: { $0.id == message.id }) else { return }
        messages[index].isRead = true
        readIDs.insert(message.id)
        persistReadIDs()
    }

    func markAllAsRead() {
        for i in messages.indices {
            messages[i].isRead = true
        }
        readIDs = Set(messages.map(\.id))
        persistReadIDs()
    }

    func deleteMessage(_ message: Message) {
        guard message.type != .pinned else { return }
        messages.removeAll { $0.id == message.id }
    }

    func deleteAllMessages() {
        messages.removeAll { $0.type != .pinned }
    }

    // MARK: - GitHub Sync

    func syncFromGitHub() async {
        guard !isSyncing else { return }
        isSyncing = true
        syncError = nil
        defer { isSyncing = false }

        do {
            let releases = try await GitHubService.fetchReleases()
            messages = applyReadState(releases)
        } catch {
            syncError = error.localizedDescription
        }
    }

    // MARK: - Douban

    func fetchDoubanMovie() async {
        guard !isFetchingDouban else { return }
        isFetchingDouban = true
        doubanError = nil
        defer { isFetchingDouban = false }

        do {
            doubanMovie = try await DoubanService.fetchTodayMovie()
        } catch {
            doubanError = error.localizedDescription
        }
    }

    // MARK: - Mock data (fallback)

    private func loadMockData() {
        let now = Date()
        let raw: [Message] = [
            Message(
                id: "1",
                title: "欢迎使用 MediaCenter",
                content: "应用已成功安装，你可以在这里浏览影视内容、观看直播。",
                timestamp: now.addingTimeInterval(-3600),
                isRead: false,
                type: .system
            ),
            Message(
                id: "2",
                title: "配置 GitHub Token",
                content: "前往 GitHub Settings → Developer settings → Personal access tokens 创建 Token（勾选 repo 权限），然后联系开发者内嵌到 App 中。",
                timestamp: now.addingTimeInterval(-7200),
                isRead: false,
                type: .system
            ),
        ]
        messages = applyReadState(raw)
    }

    // MARK: - Persistence

    private func persistReadIDs() {
        UserDefaults.standard.set(Array(readIDs), forKey: "readMessageIDs")
    }

    private func applyReadState(_ msgs: [Message]) -> [Message] {
        msgs.map { msg in
            var m = msg
            if readIDs.contains(m.id) { m.isRead = true }
            return m
        }
    }
}
