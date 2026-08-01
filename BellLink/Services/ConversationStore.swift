import Foundation
import OSLog

@MainActor
final class ConversationStore: ObservableObject {
    static let shared = ConversationStore()
    #if APPSTORE_BUILD
    static let supportsICloudChatSync = false
    #else
    static let supportsICloudChatSync = true
    #endif

    @Published var savedConversations: [SavedConversation] = []
    @Published private(set) var lastError: String?
    @Published private(set) var iCloudAvailable = false

    /// Off by default. When enabled, save/delete/load also mirror to iCloud Drive Documents.
    /// Never reports enabled when iCloud is unavailable — avoids contradictory UI state.
    var iCloudChatSyncEnabled: Bool {
        get {
            guard Self.supportsICloudChatSync else { return false }
            let wanted = UserDefaults.standard.bool(forKey: "iCloudChatSyncEnabled")
            return wanted && iCloudAvailable
        }
        set {
            guard Self.supportsICloudChatSync else {
                UserDefaults.standard.set(false, forKey: "iCloudChatSyncEnabled")
                return
            }
            if newValue {
                UserDefaults.standard.set(true, forKey: "iCloudChatSyncEnabled")
                objectWillChange.send()
                Task { @MainActor in
                    await refreshUbiquityOffMain()
                    if iCloudAvailable {
                        mirrorAllLocalToUbiquity()
                        mergeFromUbiquity()
                    } else {
                        UserDefaults.standard.set(false, forKey: "iCloudChatSyncEnabled")
                        objectWillChange.send()
                    }
                }
            } else {
                UserDefaults.standard.set(false, forKey: "iCloudChatSyncEnabled")
                objectWillChange.send()
            }
        }
    }

    private let log = Logger(subsystem: "uk.mesut.ApiChatLite", category: "ConversationStore")
    private var ubiquityDirectoryURL: URL?

    private var localDirectoryURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ApiChatLite_Chats", isDirectory: true)
    }

    private init() {
        // Local chats first — never block first paint on ubiquity.
        loadAll()
        guard Self.supportsICloudChatSync else {
            UserDefaults.standard.set(false, forKey: "iCloudChatSyncEnabled")
            return
        }
        Task { await refreshUbiquityOffMain() }
        NotificationCenter.default.addObserver(
            forName: NSNotification.Name.NSUbiquityIdentityDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                await self?.refreshUbiquityOffMain()
                if self?.iCloudChatSyncEnabled == true {
                    self?.mergeFromUbiquity()
                }
            }
        }
    }

    /// `url(forUbiquityContainerIdentifier:)` can stall for seconds — keep it off the main actor.
    private func refreshUbiquityOffMain() async {
        guard Self.supportsICloudChatSync else { return }
        let root = await Task.detached(priority: .utility) {
            FileManager.default.url(forUbiquityContainerIdentifier: nil)
        }.value
        applyUbiquityRoot(root)
        if iCloudChatSyncEnabled {
            mergeFromUbiquity()
        }
    }

    private func applyUbiquityRoot(_ root: URL?) {
        guard let root else {
            ubiquityDirectoryURL = nil
            iCloudAvailable = false
            objectWillChange.send()
            return
        }
        let docs = root.appendingPathComponent("Documents/ApiChatLite_Chats", isDirectory: true)
        try? FileManager.default.createDirectory(at: docs, withIntermediateDirectories: true)
        ubiquityDirectoryURL = docs
        iCloudAvailable = true
        objectWillChange.send()
    }

    private func refreshUbiquity() {
        // Sync path for settings toggles — still prefer async when possible.
        Task { await refreshUbiquityOffMain() }
    }

    private var shouldMirror: Bool {
        iCloudChatSyncEnabled && ubiquityDirectoryURL != nil
    }

    func loadAll() {
        ensureLocalDirectory()
        var byID: [UUID: SavedConversation] = [:]
        for conv in decodeConversations(in: localDirectoryURL) {
            byID[conv.id] = conv
        }
        if shouldMirror, let ubi = ubiquityDirectoryURL {
            for conv in decodeConversations(in: ubi) {
                if let existing = byID[conv.id] {
                    if conv.date > existing.date { byID[conv.id] = conv }
                } else {
                    byID[conv.id] = conv
                }
            }
            // Persist merged winners locally so offline opens still work.
            for conv in byID.values {
                write(conv, to: localDirectoryURL)
            }
        }
        savedConversations = Self.sorted(Array(byID.values))
    }

    @discardableResult
    func save(_ conversation: SavedConversation) -> Bool {
        ensureLocalDirectory()
        let okLocal = write(conversation, to: localDirectoryURL)
        if shouldMirror, let ubi = ubiquityDirectoryURL {
            _ = write(conversation, to: ubi)
        }
        if okLocal {
            if let idx = savedConversations.firstIndex(where: { $0.id == conversation.id }) {
                savedConversations[idx] = conversation
            } else {
                savedConversations.insert(conversation, at: 0)
            }
            savedConversations = Self.sorted(savedConversations)
            lastError = nil
        } else {
            lastError = "Could not save chat."
        }
        return okLocal
    }

    func delete(_ id: UUID) {
        let name = "\(id.uuidString).json"
        try? FileManager.default.removeItem(at: localDirectoryURL.appendingPathComponent(name))
        if shouldMirror, let ubi = ubiquityDirectoryURL {
            try? FileManager.default.removeItem(at: ubi.appendingPathComponent(name))
        }
        savedConversations.removeAll { $0.id == id }
    }

    /// Pin stays in Recents/Pinned; archive clears pin.
    @discardableResult
    func setPinned(_ id: UUID, _ pinned: Bool) -> Bool {
        guard var conversation = conversation(id: id) else { return false }
        conversation.isPinned = pinned
        conversation.pinnedAt = pinned ? Date() : nil
        if pinned { conversation.isArchived = false }
        return save(conversation)
    }

    @discardableResult
    func setArchived(_ id: UUID, _ archived: Bool) -> Bool {
        guard var conversation = conversation(id: id) else { return false }
        conversation.isArchived = archived
        if archived {
            conversation.isPinned = false
            conversation.pinnedAt = nil
        }
        return save(conversation)
    }

    func conversation(id: UUID) -> SavedConversation? {
        savedConversations.first { $0.id == id }
    }

    var pinnedConversations: [SavedConversation] {
        savedConversations.filter { $0.isPinned && !$0.isArchived }
    }

    var recentConversations: [SavedConversation] {
        savedConversations.filter { !$0.isPinned && !$0.isArchived }
    }

    var archivedConversations: [SavedConversation] {
        savedConversations.filter(\.isArchived)
    }

    /// Pinned first (newest pin), then by activity date. Archived sort by date only.
    static func sorted(_ conversations: [SavedConversation]) -> [SavedConversation] {
        conversations.sorted { lhs, rhs in
            if lhs.isArchived != rhs.isArchived {
                return !lhs.isArchived && rhs.isArchived
            }
            if lhs.isPinned != rhs.isPinned {
                return lhs.isPinned && !rhs.isPinned
            }
            if lhs.isPinned && rhs.isPinned {
                let l = lhs.pinnedAt ?? lhs.date
                let r = rhs.pinnedAt ?? rhs.date
                if l != r { return l > r }
            }
            return lhs.date > rhs.date
        }
    }

    /// Pull any ubiquity chats not yet local (or newer), then refresh the list.
    func mergeFromUbiquity() {
        guard shouldMirror else { return }
        loadAll()
    }

    private func mirrorAllLocalToUbiquity() {
        guard shouldMirror, let ubi = ubiquityDirectoryURL else { return }
        for conv in decodeConversations(in: localDirectoryURL) {
            _ = write(conv, to: ubi)
        }
    }

    private func ensureLocalDirectory() {
        let fm = FileManager.default
        if !fm.fileExists(atPath: localDirectoryURL.path) {
            try? fm.createDirectory(at: localDirectoryURL, withIntermediateDirectories: true)
        }
    }

    private func decodeConversations(in directory: URL) -> [SavedConversation] {
        let fm = FileManager.default
        guard fm.fileExists(atPath: directory.path),
              let urls = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        else { return [] }
        var loaded: [SavedConversation] = []
        for url in urls where url.pathExtension == "json" {
            if let data = try? Data(contentsOf: url),
               let conv = try? JSONDecoder().decode(SavedConversation.self, from: data) {
                loaded.append(conv)
            }
        }
        return loaded
    }

    @discardableResult
    private func write(_ conversation: SavedConversation, to directory: URL) -> Bool {
        let fm = FileManager.default
        if !fm.fileExists(atPath: directory.path) {
            do {
                try fm.createDirectory(at: directory, withIntermediateDirectories: true)
            } catch {
                log.error("createDirectory failed: \(error.localizedDescription, privacy: .public)")
                return false
            }
        }
        let fileURL = directory.appendingPathComponent("\(conversation.id.uuidString).json")
        do {
            let data = try JSONEncoder().encode(conversation)
            try data.write(to: fileURL, options: .atomic)
            try? fm.setAttributes(
                [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                ofItemAtPath: fileURL.path)
            return true
        } catch {
            log.error("save failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }
}
