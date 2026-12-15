import Foundation
import SwiftData

@Model
final class Conversation {
    @Attribute(.unique) var id: UUID
    var title: String
    var createdAt: Date
    var updatedAt: Date
    var isPinned: Bool
    var folderID: UUID?

    @Relationship(deleteRule: .cascade, inverse: \Message.conversation)
    var messages: [Message]

    var sortedMessages: [Message] {
        messages.sorted { $0.timestamp < $1.timestamp }
    }

    var lastMessage: Message? {
        sortedMessages.last
    }

    var previewText: String {
        lastMessage?.content.text?.prefix(100).description ?? "New conversation"
    }

    init(title: String = "New Chat") {
        self.id = UUID()
        self.title = title
        self.createdAt = Date()
        self.updatedAt = Date()
        self.isPinned = false
        self.messages = []
    }

    func addMessage(_ message: Message) {
        messages.append(message)
        updatedAt = Date()
        if title == "New Chat", let text = message.content.text, message.role == .user {
            title = String(text.prefix(50))
        }
    }
}

enum ConversationGroup: String, CaseIterable {
    case today, yesterday, thisWeek, thisMonth, older

    var displayName: String {
        switch self {
        case .today: return "Today"
        case .yesterday: return "Yesterday"
        case .thisWeek: return "This Week"
        case .thisMonth: return "This Month"
        case .older: return "Older"
        }
    }

    static func group(for date: Date) -> ConversationGroup {
        let calendar = Calendar.current
        let now = Date()
        if calendar.isDateInToday(date) { return .today }
        if calendar.isDateInYesterday(date) { return .yesterday }
        if let weekAgo = calendar.date(byAdding: .day, value: -7, to: now), date > weekAgo { return .thisWeek }
        if let monthAgo = calendar.date(byAdding: .month, value: -1, to: now), date > monthAgo { return .thisMonth }
        return .older
    }
}

@Model
final class Folder {
    @Attribute(.unique) var id: UUID
    var name: String
    var icon: String
    var createdAt: Date

    init(name: String, icon: String = "folder") {
        self.id = UUID()
        self.name = name
        self.icon = icon
        self.createdAt = Date()
    }
}
