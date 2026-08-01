import Foundation

/// Central persistence for theme JSON. Background bytes stay in ThemeBackgroundStore.
actor ThemeStorageService {
    static let shared = ThemeStorageService()

    static let themeFileName = "current-theme.json"
    static let migrationFlagKey = "themeEngine.migration.v1.done"
    static let appearanceModeKey = "themeMode"

    private let fileManager = FileManager.default
    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }()
    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    private var themesDirectory: URL {
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return base.appendingPathComponent("Themes", isDirectory: true)
    }

    private var themeURL: URL {
        themesDirectory.appendingPathComponent(Self.themeFileName)
    }

    func prepare() throws {
        try fileManager.createDirectory(at: themesDirectory, withIntermediateDirectories: true)
        try fileManager.createDirectory(
            at: themesDirectory.appendingPathComponent("Backgrounds", isDirectory: true),
            withIntermediateDirectories: true
        )
    }

    func loadTheme() throws -> AppTheme? {
        try prepare()
        guard fileManager.fileExists(atPath: themeURL.path) else { return nil }
        let data = try Data(contentsOf: themeURL)
        var theme = try decoder.decode(AppTheme.self, from: data)
        if theme.version < AppTheme.currentVersion {
            theme.version = AppTheme.currentVersion
        }
        return theme
    }

    func saveTheme(_ theme: AppTheme) throws {
        try prepare()
        var copy = theme
        copy.version = AppTheme.currentVersion
        let data = try encoder.encode(copy)
        try data.write(to: themeURL, options: .atomic)
    }

    func exportData(theme: AppTheme, appearanceMode: ThemeMode) throws -> Data {
        let doc = ThemeExportDocument(theme: theme, appearanceMode: appearanceMode)
        let pretty = JSONEncoder()
        pretty.outputFormatting = [.prettyPrinted, .sortedKeys]
        pretty.dateEncodingStrategy = .iso8601
        return try pretty.encode(doc)
    }

    func importData(_ data: Data) throws -> (AppTheme, ThemeMode?) {
        if let doc = try? decoder.decode(ThemeExportDocument.self, from: data) {
            var theme = doc.theme
            theme.version = AppTheme.currentVersion
            // Photos are never embedded — clear dangling image refs.
            if theme.background.kind == .image {
                theme.background.kind = .solid
                theme.background.imageFileName = nil
            }
            let mode = ThemeMode(rawValue: doc.appearanceMode)
            return (theme, mode)
        }
        var theme = try decoder.decode(AppTheme.self, from: data)
        theme.version = AppTheme.currentVersion
        if theme.background.kind == .image {
            theme.background.kind = .solid
            theme.background.imageFileName = nil
        }
        return (theme, nil)
    }

    func resetStorage(deletingBackgrounds: Bool) throws {
        try prepare()
        if fileManager.fileExists(atPath: themeURL.path) {
            try fileManager.removeItem(at: themeURL)
        }
        if deletingBackgrounds {
            let bg = themesDirectory.appendingPathComponent("Backgrounds", isDirectory: true)
            if fileManager.fileExists(atPath: bg.path) {
                try fileManager.removeItem(at: bg)
            }
            try fileManager.createDirectory(at: bg, withIntermediateDirectories: true)
        }
    }
}
