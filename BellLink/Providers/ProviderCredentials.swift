import Foundation

struct ResolvedAuth {
    var token: String
}

/// Resolves provider auth from Keychain API keys.
///
/// Connection checks are cached — SwiftUI bodies must never hit Keychain on every
/// render (synchronizable SecItemCopyMatching on the main thread freezes launch).
enum ProviderCredentials {
    private static let lock = NSLock()
    private static var statusCache: [String: Bool] = [:]
    private static var tokenCache: [String: String] = [:]

    @MainActor
    static func resolve(_ id: String) async -> ResolvedAuth? {
        if let cached = cachedToken(for: id) {
            noteCached(id, connected: true)
            return ResolvedAuth(token: cached)
        }
        if let key = Keychain.get(Keychain.providerKey(id))?
            .trimmingCharacters(in: .whitespacesAndNewlines), !key.isEmpty {
            cacheToken(key, for: id)
            noteCached(id, connected: true)
            return ResolvedAuth(token: key)
        }
        cacheToken(nil, for: id)
        noteCached(id, connected: false)
        return nil
    }

    /// Cached Keychain presence check. Safe to call from view bodies.
    static func isConnected(_ id: String) -> Bool {
        lock.lock()
        if let cached = statusCache[id] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let connected = readConnected(id)
        noteCached(id, connected: connected)
        return connected
    }

    /// One-shot warm for known BYOK providers. Call from app launch before first frame work.
    static func warmKnownProviders() {
        let accounts = Keychain.providerCredentialAccounts()
        for id in ProviderID.allKnown where !ProviderID.isApple(id) {
            noteCached(id, connected: accounts.contains(Keychain.providerKey(id)))
        }
    }

    /// Call after a Keychain write/clear for a provider so UI observes the change.
    static func didUpdateKey(for id: String, token: String? = nil) {
        cacheToken(token, for: id)
        noteCached(id, connected: token != nil)
    }

    static func invalidate(_ id: String? = nil) {
        lock.lock()
        defer { lock.unlock() }
        if let id {
            statusCache.removeValue(forKey: id)
            tokenCache.removeValue(forKey: id)
        } else {
            statusCache.removeAll()
            tokenCache.removeAll()
        }
    }

    private static func readConnected(_ id: String) -> Bool {
        guard let key = Keychain.get(Keychain.providerKey(id))?
            .trimmingCharacters(in: .whitespacesAndNewlines) else { return false }
        return !key.isEmpty
    }

    private static func noteCached(_ id: String, connected: Bool) {
        lock.lock()
        statusCache[id] = connected
        lock.unlock()
    }

    private static func cachedToken(for id: String) -> String? {
        lock.lock()
        defer { lock.unlock() }
        return tokenCache[id]
    }

    private static func cacheToken(_ token: String?, for id: String) {
        lock.lock()
        if let token, !token.isEmpty {
            tokenCache[id] = token
        } else {
            tokenCache.removeValue(forKey: id)
        }
        lock.unlock()
    }
}
