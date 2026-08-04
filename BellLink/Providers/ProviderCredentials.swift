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

    @MainActor
    static func resolve(_ id: String) async -> ResolvedAuth? {
        if let key = Keychain.get(Keychain.providerKey(id))?
            .trimmingCharacters(in: .whitespacesAndNewlines), !key.isEmpty {
            noteCached(id, connected: true)
            return ResolvedAuth(token: key)
        }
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
        #if os(macOS)
        // One local-only query avoids one Keychain authorization attempt per
        // saved provider during startup.
        let accounts = Keychain.localProviderAccounts()
        lock.lock()
        for id in ProviderID.allKnown where !ProviderID.isApple(id) {
            statusCache[id] = accounts.contains(Keychain.providerKey(id))
        }
        lock.unlock()
        #else
        for id in ProviderID.allKnown where !ProviderID.isApple(id) {
            _ = isConnected(id)
        }
        #endif
    }

    /// Call after a Keychain write/clear for a provider so UI observes the change.
    static func didUpdateKey(for id: String) {
        let connected = readConnected(id)
        noteCached(id, connected: connected)
    }

    static func invalidate(_ id: String? = nil) {
        lock.lock()
        defer { lock.unlock() }
        if let id {
            statusCache.removeValue(forKey: id)
        } else {
            statusCache.removeAll()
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
}
