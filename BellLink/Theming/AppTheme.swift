import Foundation

/// Semantic color roles for chat chrome. Brand pepper yellow is never a role here.
enum ThemeRole: String, Codable, CaseIterable, Identifiable, Sendable {
    case chatBackground
    case toolbarBackground
    case toolbarForeground
    case userBubbleBackground
    case userBubbleForeground
    case assistantBubbleBackground
    case assistantBubbleForeground
    case composerBackground
    case composerForeground
    case accent
    case accentOnAccent
    case codeBackground
    case codeForeground
    case drawerBackground
    case drawerForeground
    case drawerAccent
    case secondaryLabel
    case separator
    case chipFill

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .chatBackground: return "Chat Background"
        case .toolbarBackground: return "Toolbar Background"
        case .toolbarForeground: return "Toolbar Text"
        case .userBubbleBackground: return "User Message"
        case .userBubbleForeground: return "User Message Text"
        case .assistantBubbleBackground: return "Assistant Message"
        case .assistantBubbleForeground: return "Assistant Message Text"
        case .composerBackground: return "Composer Background"
        case .composerForeground: return "Composer Text"
        case .accent: return "Accent"
        case .accentOnAccent: return "On Accent"
        case .codeBackground: return "Code Background"
        case .codeForeground: return "Code Text"
        case .drawerBackground: return "Drawer Background"
        case .drawerForeground: return "Drawer Text"
        case .drawerAccent: return "Drawer Accent"
        case .secondaryLabel: return "Secondary Text"
        case .separator: return "Separator"
        case .chipFill: return "Chip Fill"
        }
    }

    var editorSection: ThemeEditorSection {
        switch self {
        case .chatBackground, .toolbarBackground, .toolbarForeground:
            return .surfaces
        case .userBubbleBackground, .userBubbleForeground, .assistantBubbleBackground, .assistantBubbleForeground:
            return .messages
        case .composerBackground, .composerForeground, .accent, .accentOnAccent:
            return .composer
        case .codeBackground, .codeForeground:
            return .code
        case .drawerBackground, .drawerForeground, .drawerAccent:
            return .drawer
        case .secondaryLabel, .separator, .chipFill:
            return .chrome
        }
    }
}

enum ThemeEditorSection: String, CaseIterable, Identifiable, Sendable {
    case surfaces, messages, composer, code, drawer, chrome
    var id: String { rawValue }
    var title: String {
        switch self {
        case .surfaces: return "Surfaces"
        case .messages: return "Messages"
        case .composer: return "Composer & Accent"
        case .code: return "Code"
        case .drawer: return "History Drawer"
        case .chrome: return "Chrome"
        }
    }
}

enum ThemePresetID: String, Codable, CaseIterable, Identifiable, Sendable {
    case bellLink
    case midnight
    case paper
    case ocean
    case custom

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .bellLink: return "Bell Link"
        case .midnight: return "Midnight"
        case .paper: return "Paper"
        case .ocean: return "Ocean"
        case .custom: return "Custom"
        }
    }
}

enum ChatBackgroundKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case none
    case solid
    case gradient
    case image

    var id: String { rawValue }

    var label: String {
        switch self {
        case .none: return "None"
        case .solid: return "Solid"
        case .gradient: return "Gradient"
        case .image: return "Image"
        }
    }
}

enum ChatReadabilityMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case automatic
    case lightScrim
    case darkScrim
    case dim
    case off

    var id: String { rawValue }

    var label: String {
        switch self {
        case .automatic: return "Automatic"
        case .lightScrim: return "Light Scrim"
        case .darkScrim: return "Dark Scrim"
        case .dim: return "Dim Image"
        case .off: return "Off"
        }
    }
}

/// Normalized image transform for repositioning (center origin).
struct ThemeImageTransform: Codable, Equatable, Sendable {
    /// 1 = fit width; values above zoom in.
    var scale: Double
    /// Horizontal offset as fraction of container width (−1…1).
    var offsetX: Double
    /// Vertical offset as fraction of container height (−1…1).
    var offsetY: Double

    static let identity = ThemeImageTransform(scale: 1, offsetX: 0, offsetY: 0)

    init(scale: Double = 1, offsetX: Double = 0, offsetY: Double = 0) {
        self.scale = min(max(scale, 0.5), 3)
        self.offsetX = min(max(offsetX, -1), 1)
        self.offsetY = min(max(offsetY, -1), 1)
    }
}

struct ChatBackgroundConfig: Codable, Equatable, Sendable {
    var kind: ChatBackgroundKind
    var solid: ThemeColor
    var gradientStart: ThemeColor
    var gradientEnd: ThemeColor
    /// Relative filename under Application Support/Themes/Backgrounds/ — never base64.
    var imageFileName: String?
    var imageTransform: ThemeImageTransform
    var readability: ChatReadabilityMode

    static let none = ChatBackgroundConfig(
        kind: .none,
        solid: ThemeColor(hex: "FFFFFF"),
        gradientStart: ThemeColor(hex: "E8F1F8"),
        gradientEnd: ThemeColor(hex: "FFFFFF"),
        imageFileName: nil,
        imageTransform: .identity,
        readability: .automatic
    )
}

/// Versioned app theme document (JSON export/import friendly; photos excluded).
struct AppTheme: Codable, Equatable, Sendable {
    static let currentVersion = 1

    var version: Int
    var presetID: ThemePresetID
    var name: String
    /// Light-appearance palette (also used when appearance is forced light).
    var light: ThemePalette
    /// Dark-appearance palette.
    var dark: ThemePalette
    var background: ChatBackgroundConfig

    static var `default`: AppTheme { ThemePresets.bellLink }

    func palette(forDark: Bool) -> ThemePalette {
        forDark ? dark : light
    }

    mutating func setColor(_ color: ThemeColor, role: ThemeRole, dark forDark: Bool) {
        if forDark { dark[role] = color } else { light[role] = color }
        if presetID != .custom { presetID = .custom; name = ThemePresetID.custom.displayName }
    }

    func color(_ role: ThemeRole, dark: Bool) -> ThemeColor {
        palette(forDark: dark)[role]
    }
}

struct ThemePalette: Codable, Equatable, Sendable {
    var colors: [String: ThemeColor]

    init(colors: [ThemeRole: ThemeColor]) {
        self.colors = Dictionary(uniqueKeysWithValues: colors.map { ($0.key.rawValue, $0.value) })
    }

    subscript(role: ThemeRole) -> ThemeColor {
        get {
            colors[role.rawValue] ?? ThemePresets.bellLinkLight[role]
        }
        set {
            colors[role.rawValue] = newValue
        }
    }
}

/// Export envelope — never embeds photo bytes.
struct ThemeExportDocument: Codable, Equatable, Sendable {
    var version: Int
    var theme: AppTheme
    var appearanceMode: String
    var exportedAt: Date
    /// Reminder for importers; image files are omitted in v1.
    var notes: String

    init(theme: AppTheme, appearanceMode: ThemeMode) {
        var stripped = theme
        if stripped.background.kind == .image {
            stripped.background.kind = .solid
            stripped.background.imageFileName = nil
            stripped.background.imageTransform = .identity
        }
        self.version = AppTheme.currentVersion
        self.theme = stripped
        self.appearanceMode = appearanceMode.rawValue
        self.exportedAt = Date()
        self.notes = "Background photos are not included in v1 export. Re-add images after import."
    }
}
