import Foundation
import Security
import OSLog

/// Stores API keys in Keychain.
///
/// iOS can use iCloud Keychain when the app has the matching entitlement. The
/// direct-distribution macOS build intentionally stays local because it does
/// not request iCloud Keychain access; querying synchronizable items there
/// causes missing-entitlement prompts and noisy launch failures.
enum Keychain {
    #if os(macOS)
    // Keep direct-distribution credentials in a new local namespace. Older
    // releases used the shared/iCloud service, whose ACLs can repeatedly
    // prompt after an ad-hoc app update. Existing keys are not probed or
    // migrated silently; saving a key in this build creates a clean local item.
    private static let service = "uk.mesut.ApiChatLite.macOS"
    #else
    private static let service = "uk.mesut.ApiChatLite.secrets"
    #endif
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
        } else {
            // Omitted means “search either scope”. On a direct-distribution
            // macOS build that can make Security try iCloud items and present
            // one authorization prompt per account. Keep this build local.
            query[kSecAttrSynchronizable as String] = false
        }
        return query
    }

    /// Returns local accounts for this service with one presence-only query.
    /// Secret values are never returned to the caller.
    static func localProviderAccounts() -> Set<String> {
        #if os(macOS)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrSynchronizable as String: false,
            kSecReturnAttributes as String: true,
            kSecMatchLimit as String: kSecMatchLimitAll
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess else { return [] }
        let rows = (result as? [[String: Any]]) ?? []
        return Set(rows.compactMap { $0[kSecAttrAccount as String] as? String })
        #else
        return []
        #endif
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
        #elseif os(macOS)
        // Legacy macOS Keychain ACLs are tied to the exact ad-hoc build and
        // cause an authorization dialog after every update. Trust this app's
        // path for the new local item instead; no iCloud/synchronizable ACL is
        // involved.
        if let access = macOSApplicationAccess() {
            add[kSecAttrAccess as String] = access
        }
        #endif
        return SecItemAdd(add as CFDictionary, nil)
    }

    #if os(macOS)
    private static func macOSApplicationAccess() -> SecAccess? {
        var trustedApplication: SecTrustedApplication?
        guard SecTrustedApplicationCreateFromPath(nil, &trustedApplication) == errSecSuccess,
              let trustedApplication else {
            return nil
        }
        var access: SecAccess?
        let trustedApplications: CFArray = [trustedApplication] as CFArray
        guard SecAccessCreate("Bell Link provider credential" as CFString,
                              trustedApplications,
                              &access) == errSecSuccess else {
            return nil
        }
        return access
    }
    #endif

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
import Foundation
import Security
import OSLog

/// Stores API keys in Keychain.
///
/// iOS can use iCloud Keychain when the app has the matching entitlement. The
/// direct-distribution macOS build intentionally stays local because it does
/// not request iCloud Keychain access; querying synchronizable items there
/// causes missing-entitlement prompts and noisy launch failures.
enum Keychain {
    #if os(macOS)
    // Keep direct-distribution credentials in a new local namespace. Older
    // releases used the shared/iCloud service, whose ACLs can repeatedly
    // prompt after an ad-hoc app update. Existing keys are not probed or
    // migrated silently; saving a key in this build creates a clean local item.
    private static let service = "uk.mesut.ApiChatLite.macOS"
    #else
    private static let service = "uk.mesut.ApiChatLite.secrets"
    #endif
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
        } else {
            // Omitted means “search either scope”. On a direct-distribution
            // macOS build that can make Security try iCloud items and present
            // one authorization prompt per account. Keep this build local.
            query[kSecAttrSynchronizable as String] = false
        }
        return query
    }

    /// Returns local accounts for this service with one presence-only query.
    /// Secret values are never returned to the caller.
    static func localProviderAccounts() -> Set<String> {
        #if os(macOS)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrSynchronizable as String: false,
            kSecReturnAttributes as String: true,
            kSecMatchLimit as String: kSecMatchLimitAll
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess else { return [] }
        let rows = (result as? [[String: Any]]) ?? []
        return Set(rows.compactMap { $0[kSecAttrAccount as String] as? String })
        #else
        return []
        #endif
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
        #elseif os(macOS)
        // Legacy macOS Keychain ACLs are tied to the exact ad-hoc build and
        // cause an authorization dialog after every update. Trust this app's
        // path for the new local item instead; no iCloud/synchronizable ACL is
        // involved.
        if let access = macOSApplicationAccess() {
            add[kSecAttrAccess as String] = access
        }
        #endif
        return SecItemAdd(add as CFDictionary, nil)
    }

    #if os(macOS)
    private static func macOSApplicationAccess() -> SecAccess? {
        var trustedApplication: SecTrustedApplication?
        guard SecTrustedApplicationCreateFromPath(nil, &trustedApplication) == errSecSuccess,
              let trustedApplication else {
            return nil
        }
        var access: SecAccess?
        let trustedApplications: CFArray = [trustedApplication] as CFArray
        guard SecAccessCreate("Bell Link provider credential" as CFString,
                              trustedApplications,
                              &access) == errSecSuccess else {
            return nil
        }
        return access
    }
    #endif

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
import Foundation
import Security
import OSLog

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
