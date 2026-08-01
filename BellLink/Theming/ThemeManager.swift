import Combine
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// Owns applied + draft themes, appearance mode, and debounced persistence.
@MainActor
final class ThemeManager: ObservableObject {
    static let shared = ThemeManager()

    @Published private(set) var appliedTheme: AppTheme
    @Published private(set) var draftTheme: AppTheme?
    @Published var appearanceMode: ThemeMode {
        didSet {
            UserDefaults.standard.set(appearanceMode.rawValue, forKey: ThemeStorageService.appearanceModeKey)
            CloudPrefs.set(appearanceMode.rawValue, forKey: "themeMode")
            schedulePersist()
        }
    }

    /// Decoded chat background image — loaded once per file change, not per drawer frame.
    @Published private(set) var cachedBackgroundImage: UIImage?
    @Published private(set) var isEditing = false
    @Published var lastError: String?

    private var persistTask: Task<Void, Never>?
    private var imageLoadTask: Task<Void, Never>?
    private var cachedImageFileName: String?
    private var didBootstrap = false
    private let persistDelayNanos: UInt64 = 350_000_000

    private init() {
        let modeRaw = UserDefaults.standard.string(forKey: ThemeStorageService.appearanceModeKey)
            ?? ThemeMode.system.rawValue
        self.appearanceMode = ThemeMode(rawValue: modeRaw) ?? .system
        self.appliedTheme = .default
        ThemeRuntime.update(self.appliedTheme)
    }

    var activeTheme: AppTheme { draftTheme ?? appliedTheme }

    var hasUnsavedDraft: Bool {
        guard let draftTheme else { return false }
        return draftTheme != appliedTheme
    }

    // MARK: - Lifecycle

    func bootstrap() async {
        guard !didBootstrap else { return }
        didBootstrap = true
        do {
            try await ThemeStorageService.shared.prepare()
            if let stored = try await ThemeStorageService.shared.loadTheme() {
                appliedTheme = stored
            }
        } catch {
            lastError = error.localizedDescription
        }
        await ThemeMigration.migrateIfNeeded(into: self)
        ThemeRuntime.update(activeTheme)
        await reloadBackgroundImageIfNeeded(for: appliedTheme.background)
        syncLegacyAccentMirror()
    }

    // MARK: - Draft / Apply / Cancel

    func beginEditing() {
        draftTheme = appliedTheme
        isEditing = true
        ThemeRuntime.update(activeTheme)
    }

    func cancelEditing() {
        draftTheme = nil
        isEditing = false
        ThemeRuntime.update(activeTheme)
        Task { await reloadBackgroundImageIfNeeded(for: appliedTheme.background) }
    }

    func applyEditing() {
        guard let draftTheme else { return }
        let previousImage = appliedTheme.background.imageFileName
        appliedTheme = draftTheme
        self.draftTheme = nil
        isEditing = false
        ThemeRuntime.update(appliedTheme)
        schedulePersist(immediate: true)
        syncLegacyAccentMirror()
        Task {
            await reloadBackgroundImageIfNeeded(for: appliedTheme.background)
            if let previousImage,
               previousImage != appliedTheme.background.imageFileName {
                try? await ThemeBackgroundStore.shared.delete(fileName: previousImage)
            }
        }
    }

    func replaceAppliedTheme(_ theme: AppTheme, persist: Bool) {
        appliedTheme = theme
        if !isEditing { draftTheme = nil }
        ThemeRuntime.update(activeTheme)
        if persist { schedulePersist(immediate: true) }
        Task { await reloadBackgroundImageIfNeeded(for: theme.background) }
        syncLegacyAccentMirror()
    }

    func selectPreset(_ id: ThemePresetID) {
        guard id != .custom else { return }
        var next = ThemePresets.theme(for: id)
        // Preserve background when switching palettes unless preset defines one.
        if next.background.kind == .none, let draft = draftTheme?.background ?? Optional(appliedTheme.background),
           draft.kind != .none {
            next.background = draft
        }
        mutate { $0 = next }
    }

    func resetAppearance() {
        cancelEditing()
        let previousImage = appliedTheme.background.imageFileName
        appearanceMode = .system
        appliedTheme = .default
        ThemeRuntime.update(appliedTheme)
        schedulePersist(immediate: true)
        syncLegacyAccentMirror()
        UserDefaults.standard.set(Theme.Accent.sky.rawValue, forKey: "accentColor")
        CloudPrefs.set(Theme.Accent.sky.rawValue, forKey: "accentColor")
        Task {
            await reloadBackgroundImageIfNeeded(for: appliedTheme.background)
            try? await ThemeBackgroundStore.shared.delete(fileName: previousImage)
            try? await ThemeStorageService.shared.resetStorage(deletingBackgrounds: false)
            try? await ThemeStorageService.shared.saveTheme(appliedTheme)
        }
    }

    // MARK: - Mutations (draft-aware)

    func setColor(_ color: ThemeColor, role: ThemeRole, dark: Bool) {
        mutate { theme in
            theme.setColor(color, role: role, dark: dark)
        }
    }

    func setBackground(_ config: ChatBackgroundConfig) {
        mutate { $0.background = config }
        Task { await reloadBackgroundImageIfNeeded(for: config) }
    }

    func importBackgroundImage(data: Data) async {
        do {
            let name = try await ThemeBackgroundStore.shared.importImageData(data)
            var config = activeTheme.background
            let old = config.imageFileName
            config.kind = .image
            config.imageFileName = name
            config.imageTransform = .identity
            setBackground(config)
            if let old, old != name, !isEditing {
                try? await ThemeBackgroundStore.shared.delete(fileName: old)
            }
        } catch {
            lastError = error.localizedDescription
        }
    }

    func clearBackgroundImage() {
        var config = activeTheme.background
        let old = config.imageFileName
        config.imageFileName = nil
        if config.kind == .image { config.kind = .solid }
        setBackground(config)
        cachedBackgroundImage = nil
        cachedImageFileName = nil
        if let old, !isEditing {
            Task { try? await ThemeBackgroundStore.shared.delete(fileName: old) }
        }
    }

    // MARK: - Resolve

    func resolve(
        colorScheme: ColorScheme,
        increaseContrast: Bool,
        reduceTransparency: Bool
    ) -> ResolvedTheme {
        ThemeRuntime.update(activeTheme)
        let dark = colorScheme == .dark
        return ResolvedTheme(
            from: activeTheme,
            dark: dark,
            increaseContrast: increaseContrast,
            reduceTransparency: reduceTransparency,
            backgroundImage: cachedBackgroundImage
        )
    }

    // MARK: - Export / Import

    func exportJSON() async throws -> Data {
        try await ThemeStorageService.shared.exportData(
            theme: appliedTheme,
            appearanceMode: appearanceMode
        )
    }

    func importJSON(_ data: Data) async throws {
        let (theme, mode) = try await ThemeStorageService.shared.importData(data)
        if let mode { appearanceMode = mode }
        replaceAppliedTheme(theme, persist: true)
    }

    // MARK: - Private

    private func mutate(_ body: (inout AppTheme) -> Void) {
        if isEditing {
            var draft = draftTheme ?? appliedTheme
            body(&draft)
            draftTheme = draft
            ThemeRuntime.update(draft)
        } else {
            var theme = appliedTheme
            body(&theme)
            appliedTheme = theme
            ThemeRuntime.update(theme)
            schedulePersist()
            syncLegacyAccentMirror()
        }
    }

    private func schedulePersist(immediate: Bool = false) {
        persistTask?.cancel()
        persistTask = Task { [appliedTheme] in
            if !immediate {
                try? await Task.sleep(nanoseconds: persistDelayNanos)
            }
            guard !Task.isCancelled else { return }
            do {
                try await ThemeStorageService.shared.saveTheme(appliedTheme)
            } catch {
                await MainActor.run { self.lastError = error.localizedDescription }
            }
        }
    }

    private func reloadBackgroundImageIfNeeded(for config: ChatBackgroundConfig) async {
        guard config.kind == .image, let name = config.imageFileName, !name.isEmpty else {
            cachedBackgroundImage = nil
            cachedImageFileName = nil
            return
        }
        if name == cachedImageFileName, cachedBackgroundImage != nil { return }
        imageLoadTask?.cancel()
        imageLoadTask = Task {
            let image = try? await ThemeBackgroundStore.shared.loadUIImage(fileName: name)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                self.cachedBackgroundImage = image
                self.cachedImageFileName = image == nil ? nil : name
            }
        }
    }

    /// Keep legacy accentColor key aligned for CloudPrefs / older settings labels.
    private func syncLegacyAccentMirror() {
        let accent = appliedTheme.light[.accent]
        let mapped: Theme.Accent
        switch accent.hexString.uppercased() {
        case "#0E837C": mapped = .teal
        case "#2F4FC0": mapped = .cobalt
        case "#16A06A": mapped = .emerald
        case "#47586A": mapped = .slate
        default: mapped = .sky
        }
        // Only write when it actually changed to avoid CloudPrefs churn.
        let current = UserDefaults.standard.string(forKey: "accentColor")
        if current != mapped.rawValue {
            UserDefaults.standard.set(mapped.rawValue, forKey: "accentColor")
            CloudPrefs.set(mapped.rawValue, forKey: "accentColor")
        }
        Theme.accent = mapped
    }
}
