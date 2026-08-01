import Foundation

/// Share Extension inbox. Uses App Group when provisioned.
enum ShareDraftInbox {
    static let appGroupID = "group.uk.mesut.ApiChatLite"
    static let draftKey = "shareExtensionDraft"
    static let draftAtKey = "shareExtensionDraftAt"

    /// Consumes a pending draft from the Share Extension, if any.
    static func consume() -> String? {
        guard let defaults = UserDefaults(suiteName: appGroupID),
              let text = defaults.string(forKey: draftKey),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return nil }
        defaults.removeObject(forKey: draftKey)
        defaults.removeObject(forKey: draftAtKey)
        defaults.synchronize()
        return text
    }
}
