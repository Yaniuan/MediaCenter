import Foundation

struct Message: Identifiable, Codable, Equatable {
    let id: String
    let title: String
    let content: String
    let timestamp: Date
    var isRead: Bool
    let type: MessageType
    var url: String?

    enum MessageType: String, Codable, CaseIterable {
        case system = "系统通知"
        case update = "更新提示"
        case interaction = "互动消息"
        case release = "版本更新"
        case pinned = "置顶"
        case other = "其他"
    }
}
