import Foundation

/// One-time, idempotent migration from legacy `themeMode` + `accentColor` AppStorage keys
/// into the versioned AppTheme document. Does not fight CloudPrefs after the flag is set.
enum ThemeMigration {
    static let flagKey = ThemeStorageService.migrationFlagKey

    @MainActor
    static func migrateIfNeeded(
        defaults: UserDefaults = .standard,
        into manager: ThemeManager
    ) async {
        guard defaults.bool(forKey: flagKey) == false else { return }

        let modeRaw = defaults.string(forKey: "themeMode") ?? ThemeMode.system.rawValue
        let mode = ThemeMode(rawValue: modeRaw) ?? .system

        // If a theme document already exists (e.g. restored backup), just stamp the flag.
        if let existing = try? await ThemeStorageService.shared.loadTheme() {
            // Appearance is stored separately from the theme document, so it still
            // needs to be migrated when a palette was restored from backup.
            manager.appearanceMode = mode
            manager.replaceAppliedTheme(existing, persist: false)
            defaults.set(true, forKey: flagKey)
            return
        }

        let accentRaw = defaults.string(forKey: "accentColor") ?? Theme.Accent.sky.rawValue

        var theme = ThemePresets.bellLink
        let accents = ThemePresets.accentColors(forLegacyAccent: accentRaw)
        theme.light[.accent] = accents.light
        theme.dark[.accent] = accents.dark
        theme.light[.drawerAccent] = accents.light
        theme.dark[.drawerAccent] = accents.dark
        // Treat non-sky legacy accents as a custom palette so Theme Studio shows Custom.
        if accentRaw != Theme.Accent.sky.rawValue {
            theme.presetID = .custom
            theme.name = "Custom"
        }

        manager.appearanceMode = mode
        manager.replaceAppliedTheme(theme, persist: true)
        defaults.set(true, forKey: flagKey)

        // Keep CloudPrefs mirrors coherent without thrashing: push once.
        CloudPrefs.set(mode.rawValue, forKey: "themeMode")
        CloudPrefs.set(accentRaw, forKey: "accentColor")
    }
}
