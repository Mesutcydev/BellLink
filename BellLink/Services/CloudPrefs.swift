import Foundation

/// Lightweight iCloud Key-Value sync for non-secret preferences.
/// Secrets stay in Keychain (iCloud Keychain). Chats stay on-device with file protection.
///
/// Theme documents and background images are local-only (Application Support).
/// We still mirror legacy `themeMode` / `accentColor` so devices stay roughly aligned
/// without fighting ThemeMigration after `themeEngine.migration.v1.done`.
enum CloudPrefs {
    private static let mirroredKeys = [
        "themeMode",
        "accentColor",
        "smartRoutingEnabled",
        "routingStrategy",
        "toolsEnabled",
        "activeProviderID",
        "activeModelID",
        "customBaseURL",
        "customModel",
    ]

    #if os(macOS)
    // The macOS build is distributed outside the App Store without an iCloud
    // entitlement, so NSUbiquitousKeyValueStore is unavailable. Keep the API
    // and degrade to local UserDefaults only.
    static func start() {
        pushFromUserDefaults()
    }

    static func pushFromUserDefaults() {}

    static func pullToUserDefaults() {}

    static func set(_ value: Any?, forKey key: String) {
        guard mirroredKeys.contains(key) else { return }
        UserDefaults.standard.set(value, forKey: key)
    }
    #else
    private static let store = NSUbiquitousKeyValueStore.default

    static func start() {
        NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: store,
            queue: .main
        ) { _ in
            pullToUserDefaults()
        }
        store.synchronize()
        pullToUserDefaults()
        // Push local defaults once so a fresh device can receive them later.
        pushFromUserDefaults()
    }

    static func pushFromUserDefaults() {
        let defaults = UserDefaults.standard
        for key in mirroredKeys {
            if let value = defaults.object(forKey: key) {
                store.set(value, forKey: key)
            }
        }
        store.synchronize()
    }

    static func pullToUserDefaults() {
        let defaults = UserDefaults.standard
        for key in mirroredKeys {
            if let value = store.object(forKey: key) {
                defaults.set(value, forKey: key)
            }
        }
    }

    static func set(_ value: Any?, forKey key: String) {
        guard mirroredKeys.contains(key) else { return }
        store.set(value, forKey: key)
        UserDefaults.standard.set(value, forKey: key)
        store.synchronize()
    }
    #endif
}
