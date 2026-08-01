import Foundation
import Security
import OSLog
#if os(macOS)
import LocalAuthentication
#endif

/// Stores API keys in Keychain.
///
/// iOS can use iCloud Keychain when the app has the matching entitlement. The
/// direct-distribution macOS build intentionally stays local because it does
/// not request iCloud Keychain access; querying synchronizable items there
/// causes missing-entitlement prompts and noisy launch failures.
enum Keychain {
    private static let service = "uk.mesut.ApiChatLite.secrets"
    private static let log = Logger(subsystem: "uk.mesut.ApiChatLite", category: "Keychain")

    private enum SyncScope {
        case synchronizable
        case legacyLocal
    }

    enum CommitAction: Equatable {
        case clear
        case preserve
        case store(String)
    }

    static func commitAction(for value: String?) -> CommitAction {
        guard let value else { return .clear }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return .preserve }
        return .store(trimmed)
    }

    @discardableResult
    static func set(_ value: String?, for key: String) -> Bool {
        switch commitAction(for: value) {
        case .preserve:
            return true
        case .clear:
            return delete(key)
        case .store(let trimmed):
            guard let data = trimmed.data(using: .utf8) else { return false }

            #if os(macOS)
            let localStatus = replace(data, for: key, scope: .legacyLocal)
            if localStatus == errSecSuccess { return true }

            log.error("Local Keychain write failed for \(key, privacy: .public): \(localStatus)")
            return false
            #else
            let syncStatus = replace(data, for: key, scope: .synchronizable)
            if syncStatus == errSecSuccess {
                _ = deleteItems(for: key, scope: .legacyLocal)
                return true
            }

            log.error("iCloud Keychain write failed for \(key, privacy: .public): \(syncStatus)")

            let localStatus = replace(data, for: key, scope: .legacyLocal)
            if localStatus == errSecSuccess { return true }

            log.error("Local Keychain write failed for \(key, privacy: .public): \(localStatus)")
            return false
            #endif
        }
    }

    @discardableResult
    private static func delete(_ key: String) -> Bool {
        #if os(macOS)
        let localStatus = deleteItems(for: key, scope: .legacyLocal)
        let ok: Set<OSStatus> = [errSecSuccess, errSecItemNotFound]
        return ok.contains(localStatus)
        #else
        let syncStatus = deleteItems(for: key, scope: .synchronizable)
        let localStatus = deleteItems(for: key, scope: .legacyLocal)
        let ok: Set<OSStatus> = [errSecSuccess, errSecItemNotFound]
        return ok.contains(syncStatus) && ok.contains(localStatus)
        #endif
    }

    private static func baseQuery(for key: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
        ]
    }

    private static func query(for key: String, scope: SyncScope) -> [String: Any] {
        var query = baseQuery(for: key)
        if scope == .synchronizable {
            query[kSecAttrSynchronizable as String] = true
        }
        return query
    }

    private static func replace(_ data: Data, for key: String, scope: SyncScope) -> OSStatus {
        let deleteStatus = deleteItems(for: key, scope: scope)
        guard deleteStatus == errSecSuccess || deleteStatus == errSecItemNotFound else {
            return deleteStatus
        }
        var add = query(for: key, scope: scope)
        add[kSecValueData as String] = data
        #if os(iOS)
        add[kSecAttrAccessible as String] = scope == .synchronizable
            ? kSecAttrAccessibleAfterFirstUnlock
            : kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        #else
        add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlocked
        #endif
        return SecItemAdd(add as CFDictionary, nil)
    }

    @discardableResult
    private static func deleteItems(for key: String, scope: SyncScope) -> OSStatus {
        SecItemDelete(query(for: key, scope: scope) as CFDictionary)
    }

    private static func copyString(for key: String, scope: SyncScope) -> String? {
        var query = query(for: key, scope: scope)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess,
              let data = result as? Data,
              let string = String(data: data, encoding: .utf8) else {
            return nil
        }
        return string
    }

    /// Returns account names without asking Keychain to decrypt any secret
    /// payload. This is used for launch-time connection indicators so startup
    /// does not open one password prompt per saved provider key.
    static func providerCredentialAccounts() -> Set<String> {
        #if os(macOS)
        return Set(copyAccounts(scope: .legacyLocal))
        #else
        return Set(copyAccounts(scope: .synchronizable) + copyAccounts(scope: .legacyLocal))
        #endif
    }

    private static func copyAccounts(scope: SyncScope) -> [String] {
        var query = query(for: "", scope: scope)
        query.removeValue(forKey: kSecAttrAccount as String)
        query[kSecReturnAttributes as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitAll
        #if os(macOS)
        // Metadata is sufficient for connection indicators. If the keychain
        // still requires authentication for enumeration, fail closed instead
        // of surfacing a dialog during app launch.
        let context = LAContext()
        context.interactionNotAllowed = true
        query[kSecUseAuthenticationContext as String] = context
        #endif

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess,
              let items = result as? [[String: Any]] else { return [] }
        return items.compactMap { $0[kSecAttrAccount as String] as? String }
    }

    static func get(_ key: String) -> String? {
        #if os(macOS)
        return copyString(for: key, scope: .legacyLocal)
        #else
        if let synced = copyString(for: key, scope: .synchronizable) {
            return synced
        }
        guard let legacy = copyString(for: key, scope: .legacyLocal) else { return nil }
        // Migrate once from device-local → synchronizable; do not SecItemDelete on every read.
        _ = set(legacy, for: key)
        return legacy
        #endif
    }

    static func providerKey(_ providerID: String) -> String { "llm_key_\(providerID)" }
}
