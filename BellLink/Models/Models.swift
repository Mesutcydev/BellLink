import Foundation

enum ChatRole: String, Codable {
    case user
    case assistant
    case system
    case tool
}

struct Attachment: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    var filename: String
    var mimeType: String
    var data: Data

    init(id: UUID = UUID(), filename: String, mimeType: String, data: Data) {
        self.id = id
        self.filename = filename
        self.mimeType = mimeType
        self.data = data
    }

    var isImage: Bool { mimeType.hasPrefix("image/") }

    var isPDF: Bool {
        mimeType == "application/pdf"
            || mimeType == "application/x-pdf"
            || filename.lowercased().hasSuffix(".pdf")
    }

    var isPlainTextLike: Bool {
        if mimeType.hasPrefix("text/") { return true }
        let lower = mimeType.lowercased()
        if lower.contains("json") || lower.contains("xml") || lower.contains("javascript") {
            return true
        }
        let ext = (filename as NSString).pathExtension.lowercased()
        return [
            "txt", "md", "markdown", "json", "xml", "yml", "yaml", "toml",
            "csv", "swift", "py", "js", "ts", "tsx", "css", "html", "htm",
        ].contains(ext)
    }
}

enum ResponseFeedback: String, Codable, Equatable {
    case good
    case bad
    case reported
}

struct ChatMessage: Identifiable, Codable, Equatable {
    let id: UUID
    var role: ChatRole
    var text: String
    var toolEvents: [ToolEvent]
    var attachments: [Attachment]
    var date: Date
    /// User rating for assistant responses (nil for user/system messages).
    var feedback: ResponseFeedback? = nil

    init(id: UUID = UUID(), role: ChatRole, text: String, toolEvents: [ToolEvent] = [],
         attachments: [Attachment] = [], date: Date = Date(),
         feedback: ResponseFeedback? = nil) {
        self.id = id
        self.role = role
        self.text = text
        self.toolEvents = toolEvents
        self.attachments = attachments
        self.date = date
        self.feedback = feedback
    }
}

struct ToolEvent: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var summary: String
    var status: Status

    enum Status: String, Codable { case running, success, failure }

    init(id: UUID = UUID(), name: String, summary: String, status: Status = .running) {
        self.id = id
        self.name = name
        self.summary = summary
        self.status = status
    }
}

struct SavedConversation: Identifiable, Codable {
    var id: UUID = UUID()
    var title: String
    var date: Date = Date()
    var transcript: [ChatMessage]
    var history: [LLMMessage]
    /// Provider used when the chat was last saved (optional for older saves).
    var providerID: String? = nil
    /// Model used when the chat was last saved (optional for older saves).
    var modelID: String? = nil
    /// Pinned chats stay at the top of history (mutually exclusive with archive).
    var isPinned: Bool = false
    /// When the chat was pinned — used for pin ordering. Nil for unpinned chats.
    var pinnedAt: Date? = nil
    /// Archived chats are hidden from Recents until shown in Archived.
    var isArchived: Bool = false

    enum CodingKeys: String, CodingKey {
        case id, title, date, transcript, history, providerID, modelID
        case isPinned, pinnedAt, isArchived
    }

    init(
        id: UUID = UUID(),
        title: String,
        date: Date = Date(),
        transcript: [ChatMessage],
        history: [LLMMessage],
        providerID: String? = nil,
        modelID: String? = nil,
        isPinned: Bool = false,
        pinnedAt: Date? = nil,
        isArchived: Bool = false
    ) {
        self.id = id
        self.title = title
        self.date = date
        self.transcript = transcript
        self.history = history
        self.providerID = providerID
        self.modelID = modelID
        self.isPinned = isPinned
        self.pinnedAt = pinnedAt
        self.isArchived = isArchived
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decode(String.self, forKey: .title)
        date = try c.decodeIfPresent(Date.self, forKey: .date) ?? Date()
        transcript = try c.decodeIfPresent([ChatMessage].self, forKey: .transcript) ?? []
        history = try c.decodeIfPresent([LLMMessage].self, forKey: .history) ?? []
        providerID = try c.decodeIfPresent(String.self, forKey: .providerID)
        modelID = try c.decodeIfPresent(String.self, forKey: .modelID)
        isPinned = try c.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        pinnedAt = try c.decodeIfPresent(Date.self, forKey: .pinnedAt)
        isArchived = try c.decodeIfPresent(Bool.self, forKey: .isArchived) ?? false
    }
}
