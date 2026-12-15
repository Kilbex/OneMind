import Foundation
import SwiftData

@Model
final class Message {
    @Attribute(.unique) var id: UUID
    var role: MessageRole
    var content: MessageContent
    var timestamp: Date
    var isStreaming: Bool

    @Relationship(deleteRule: .cascade, inverse: \Attachment.message)
    var attachments: [Attachment]

    @Relationship(deleteRule: .cascade)
    var audioResponse: AudioResponse?

    var conversation: Conversation?

    var hasAttachments: Bool { !attachments.isEmpty }
    var hasAudio: Bool { audioResponse != nil }

    init(role: MessageRole, content: MessageContent) {
        self.id = UUID()
        self.role = role
        self.content = content
        self.timestamp = Date()
        self.isStreaming = false
        self.attachments = []
    }

    static func user(_ text: String, attachments: [Attachment] = []) -> Message {
        let msg = Message(role: .user, content: MessageContent(text: text))
        msg.attachments = attachments
        return msg
    }

    static func assistant(_ text: String) -> Message {
        Message(role: .assistant, content: MessageContent(text: text))
    }

    static func system(_ text: String) -> Message {
        Message(role: .system, content: MessageContent(text: text))
    }

    func appendText(_ chunk: String) {
        content.text = (content.text ?? "") + chunk
    }
}

enum MessageRole: String, Codable {
    case user
    case assistant
    case system
}

struct MessageContent: Codable {
    var text: String?
    var thinkingText: String?

    init(text: String? = nil, thinkingText: String? = nil) {
        self.text = text
        self.thinkingText = thinkingText
    }
}

@Model
final class Attachment {
    @Attribute(.unique) var id: UUID
    var type: AttachmentType
    var originalURL: URL
    var fileName: String
    var fileSize: Int64
    var mimeType: String?
    var createdAt: Date

    var transcription: String?
    var extractedAudioURL: URL?
    var processingState: AttachmentProcessingState
    var processingError: String?

    var message: Message?

    var displayName: String {
        fileName.isEmpty ? originalURL.lastPathComponent : fileName
    }

    var icon: String {
        switch type {
        case .video: return "film"
        case .audio: return "waveform"
        case .document: return "doc.text"
        case .image: return "photo"
        }
    }

    init(url: URL, type: AttachmentType) {
        self.id = UUID()
        self.type = type
        self.originalURL = url
        self.fileName = url.lastPathComponent
        self.fileSize = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int64) ?? 0
        self.createdAt = Date()
        self.processingState = .pending
    }

    static func fromURL(_ url: URL) -> Attachment? {
        guard let type = AttachmentType.from(url: url) else { return nil }

        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }

        let attachmentsDir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("OneMind/attachments")
        try? FileManager.default.createDirectory(at: attachmentsDir, withIntermediateDirectories: true)

        let id = UUID()
        let ext = url.pathExtension
        let localURL = attachmentsDir.appendingPathComponent("\(id.uuidString).\(ext)")

        do {
            if FileManager.default.fileExists(atPath: localURL.path) {
                try FileManager.default.removeItem(at: localURL)
            }
            try FileManager.default.copyItem(at: url, to: localURL)
        } catch {
            return nil
        }

        let attachment = Attachment(url: localURL, type: type)
        attachment.id = id
        attachment.fileName = url.lastPathComponent
        return attachment
    }
}

enum AttachmentType: String, Codable {
    case video
    case audio
    case document
    case image

    static func from(url: URL) -> AttachmentType? {
        let ext = url.pathExtension.lowercased()
        switch ext {
        case "mp4", "mov", "m4v", "avi", "mkv", "webm": return .video
        case "mp3", "wav", "m4a", "aac", "flac", "ogg": return .audio
        case "pdf", "txt", "md", "doc", "docx", "rtf": return .document
        case "jpg", "jpeg", "png", "gif", "heic", "webp": return .image
        default: return nil
        }
    }

    var requiresTranscription: Bool {
        self == .video || self == .audio
    }
}

enum AttachmentProcessingState: String, Codable {
    case pending
    case extracting
    case transcribing
    case completed
    case failed
}

@Model
final class AudioResponse {
    @Attribute(.unique) var id: UUID
    var audioURL: URL
    var duration: TimeInterval
    var waveformData: Data?
    var voice: String
    var generatedAt: Date

    var waveform: [Float] {
        get {
            guard let data = waveformData else { return [] }
            return data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        }
        set {
            waveformData = newValue.withUnsafeBytes { Data($0) }
        }
    }

    var formattedDuration: String {
        let minutes = Int(duration) / 60
        let seconds = Int(duration) % 60
        return String(format: "%d:%02d", minutes, seconds)
    }

    init(audioURL: URL, duration: TimeInterval, voice: String) {
        self.id = UUID()
        self.audioURL = audioURL
        self.duration = duration
        self.voice = voice
        self.generatedAt = Date()
    }
}
