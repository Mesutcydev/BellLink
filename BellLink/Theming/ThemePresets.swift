import Foundation

enum ThemePresets {
    static var allSelectable: [ThemePresetID] {
        [.bellLink, .midnight, .paper, .ocean]
    }

    static func theme(for id: ThemePresetID) -> AppTheme {
        switch id {
        case .bellLink: return bellLink
        case .midnight: return midnight
        case .paper: return paper
        case .ocean: return ocean
        case .custom: return bellLink
        }
    }

    // MARK: - Bell Link (default — sky interactive, system-like surfaces)

    static let bellLinkLight = ThemePalette(colors: [
        .chatBackground: ThemeColor(hex: "FFFFFF"),
        .toolbarBackground: ThemeColor(hex: "FFFFFF"),
        .toolbarForeground: ThemeColor(hex: "1C1C1E"),
        .userBubbleBackground: ThemeColor(r: 0.122, g: 0.435, b: 0.659, a: 0.16),
        .userBubbleForeground: ThemeColor(hex: "1C1C1E"),
        .assistantBubbleBackground: ThemeColor(hex: "FFFFFF", alpha: 0),
        .assistantBubbleForeground: ThemeColor(hex: "1C1C1E"),
        .composerBackground: ThemeColor(hex: "FFFFFF", alpha: 0.55),
        .composerForeground: ThemeColor(hex: "111113"),
        .accent: ThemeColor(hex: "1F6FA8"),
        .accentOnAccent: ThemeColor(hex: "FFFFFF"),
        .codeBackground: ThemeColor(hex: "F4F4F5"),
        .codeForeground: ThemeColor(hex: "1C1C1E"),
        .drawerBackground: ThemeColor(hex: "FFFFFF"),
        .drawerForeground: ThemeColor(hex: "1C1C1E"),
        .drawerAccent: ThemeColor(hex: "1F6FA8"),
        .secondaryLabel: ThemeColor(hex: "000000", alpha: 0.48),
        .separator: ThemeColor(hex: "000000", alpha: 0.10),
        .chipFill: ThemeColor(hex: "000000", alpha: 0.06),
    ])

    static let bellLinkDark = ThemePalette(colors: [
        .chatBackground: ThemeColor(hex: "000000"),
        .toolbarBackground: ThemeColor(hex: "000000", alpha: 0.72),
        .toolbarForeground: ThemeColor(hex: "F2F2F4"),
        .userBubbleBackground: ThemeColor(r: 0.290, g: 0.639, b: 0.871, a: 0.22),
        .userBubbleForeground: ThemeColor(hex: "F2F2F4"),
        .assistantBubbleBackground: ThemeColor(hex: "000000", alpha: 0),
        .assistantBubbleForeground: ThemeColor(hex: "F2F2F4"),
        .composerBackground: ThemeColor(hex: "000000", alpha: 0.52),
        .composerForeground: ThemeColor(hex: "F0F0F2"),
        .accent: ThemeColor(hex: "4AA3DE"),
        .accentOnAccent: ThemeColor(hex: "0A0A0A"),
        .codeBackground: ThemeColor(hex: "000000", alpha: 0.55),
        .codeForeground: ThemeColor(hex: "F0F0F2"),
        .drawerBackground: ThemeColor(hex: "000000"),
        .drawerForeground: ThemeColor(hex: "F2F2F4"),
        .drawerAccent: ThemeColor(hex: "4AA3DE"),
        .secondaryLabel: ThemeColor(hex: "FFFFFF", alpha: 0.48),
        .separator: ThemeColor(hex: "FFFFFF", alpha: 0.10),
        .chipFill: ThemeColor(hex: "FFFFFF", alpha: 0.08),
    ])

    static var bellLink: AppTheme {
        AppTheme(
            version: AppTheme.currentVersion,
            presetID: .bellLink,
            name: ThemePresetID.bellLink.displayName,
            light: bellLinkLight,
            dark: bellLinkDark,
            background: .none
        )
    }

    // MARK: - Midnight

    static var midnight: AppTheme {
        AppTheme(
            version: AppTheme.currentVersion,
            presetID: .midnight,
            name: ThemePresetID.midnight.displayName,
            light: ThemePalette(colors: [
                .chatBackground: ThemeColor(hex: "E8ECF4"),
                .toolbarBackground: ThemeColor(hex: "E8ECF4"),
                .toolbarForeground: ThemeColor(hex: "121826"),
                .userBubbleBackground: ThemeColor(hex: "3D5A80"),
                .userBubbleForeground: ThemeColor(hex: "F7F9FC"),
                .assistantBubbleBackground: ThemeColor(hex: "FFFFFF", alpha: 0.72),
                .assistantBubbleForeground: ThemeColor(hex: "121826"),
                .composerBackground: ThemeColor(hex: "D9E0EE"),
                .composerForeground: ThemeColor(hex: "121826"),
                .accent: ThemeColor(hex: "5B8DEF"),
                .accentOnAccent: ThemeColor(hex: "FFFFFF"),
                .codeBackground: ThemeColor(hex: "E8ECF4"),
                .codeForeground: ThemeColor(hex: "121826"),
                .drawerBackground: ThemeColor(hex: "EEF2F8"),
                .drawerForeground: ThemeColor(hex: "121826"),
                .drawerAccent: ThemeColor(hex: "5B8DEF"),
                .secondaryLabel: ThemeColor(hex: "5A6578"),
                .separator: ThemeColor(hex: "1B2436", alpha: 0.12),
                .chipFill: ThemeColor(hex: "3D5A80", alpha: 0.12),
            ]),
            dark: ThemePalette(colors: [
                .chatBackground: ThemeColor(hex: "0B1220"),
                .toolbarBackground: ThemeColor(hex: "0B1220"),
                .toolbarForeground: ThemeColor(hex: "E6ECF8"),
                .userBubbleBackground: ThemeColor(hex: "2A3F5F"),
                .userBubbleForeground: ThemeColor(hex: "E6ECF8"),
                .assistantBubbleBackground: ThemeColor(hex: "152033"),
                .assistantBubbleForeground: ThemeColor(hex: "E6ECF8"),
                .composerBackground: ThemeColor(hex: "000000", alpha: 0.50),
                .composerForeground: ThemeColor(hex: "EEF2FA"),
                .accent: ThemeColor(hex: "7AA7FF"),
                .accentOnAccent: ThemeColor(hex: "0B1220"),
                .codeBackground: ThemeColor(hex: "000000", alpha: 0.55),
                .codeForeground: ThemeColor(hex: "C9D4EA"),
                .drawerBackground: ThemeColor(hex: "070B14"),
                .drawerForeground: ThemeColor(hex: "E6ECF8"),
                .drawerAccent: ThemeColor(hex: "7AA7FF"),
                .secondaryLabel: ThemeColor(hex: "FFFFFF", alpha: 0.48),
                .separator: ThemeColor(hex: "FFFFFF", alpha: 0.10),
                .chipFill: ThemeColor(hex: "FFFFFF", alpha: 0.08),
            ]),
            background: .none
        )
    }

    // MARK: - Paper

    static var paper: AppTheme {
        AppTheme(
            version: AppTheme.currentVersion,
            presetID: .paper,
            name: ThemePresetID.paper.displayName,
            light: ThemePalette(colors: [
                .chatBackground: ThemeColor(hex: "F7F3EA"),
                .toolbarBackground: ThemeColor(hex: "F7F3EA"),
                .toolbarForeground: ThemeColor(hex: "2A2418"),
                .userBubbleBackground: ThemeColor(hex: "E7DCC8"),
                .userBubbleForeground: ThemeColor(hex: "2A2418"),
                .assistantBubbleBackground: ThemeColor(hex: "FFFDF8", alpha: 0),
                .assistantBubbleForeground: ThemeColor(hex: "2A2418"),
                .composerBackground: ThemeColor(hex: "EFE7D8"),
                .composerForeground: ThemeColor(hex: "2A2418"),
                .accent: ThemeColor(hex: "3F6F5B"),
                .accentOnAccent: ThemeColor(hex: "F7F3EA"),
                .codeBackground: ThemeColor(hex: "E8DFCE"),
                .codeForeground: ThemeColor(hex: "2A2418"),
                .drawerBackground: ThemeColor(hex: "F3EEE3"),
                .drawerForeground: ThemeColor(hex: "2A2418"),
                .drawerAccent: ThemeColor(hex: "3F6F5B"),
                .secondaryLabel: ThemeColor(hex: "6B6254"),
                .separator: ThemeColor(hex: "2A2418", alpha: 0.12),
                .chipFill: ThemeColor(hex: "2A2418", alpha: 0.08),
            ]),
            dark: ThemePalette(colors: [
                .chatBackground: ThemeColor(hex: "1A1814"),
                .toolbarBackground: ThemeColor(hex: "1A1814"),
                .toolbarForeground: ThemeColor(hex: "F0E8D8"),
                .userBubbleBackground: ThemeColor(hex: "3A3428"),
                .userBubbleForeground: ThemeColor(hex: "F0E8D8"),
                .assistantBubbleBackground: ThemeColor(hex: "242018"),
                .assistantBubbleForeground: ThemeColor(hex: "F0E8D8"),
                .composerBackground: ThemeColor(hex: "000000", alpha: 0.50),
                .composerForeground: ThemeColor(hex: "F2EAD8"),
                .accent: ThemeColor(hex: "7DB89A"),
                .accentOnAccent: ThemeColor(hex: "1A1814"),
                .codeBackground: ThemeColor(hex: "000000", alpha: 0.55),
                .codeForeground: ThemeColor(hex: "E4DCC8"),
                .drawerBackground: ThemeColor(hex: "12100C"),
                .drawerForeground: ThemeColor(hex: "F0E8D8"),
                .drawerAccent: ThemeColor(hex: "7DB89A"),
                .secondaryLabel: ThemeColor(hex: "FFFFFF", alpha: 0.48),
                .separator: ThemeColor(hex: "FFFFFF", alpha: 0.10),
                .chipFill: ThemeColor(hex: "FFFFFF", alpha: 0.08),
            ]),
            background: .none
        )
    }

    // MARK: - Ocean

    static var ocean: AppTheme {
        AppTheme(
            version: AppTheme.currentVersion,
            presetID: .ocean,
            name: ThemePresetID.ocean.displayName,
            light: ThemePalette(colors: [
                .chatBackground: ThemeColor(hex: "F2F8FB"),
                .toolbarBackground: ThemeColor(hex: "F2F8FB"),
                .toolbarForeground: ThemeColor(hex: "0F2A36"),
                .userBubbleBackground: ThemeColor(hex: "C5E4F0"),
                .userBubbleForeground: ThemeColor(hex: "0F2A36"),
                .assistantBubbleBackground: ThemeColor(hex: "FFFFFF", alpha: 0),
                .assistantBubbleForeground: ThemeColor(hex: "0F2A36"),
                .composerBackground: ThemeColor(hex: "E1F0F6"),
                .composerForeground: ThemeColor(hex: "0F2A36"),
                .accent: ThemeColor(hex: "0E7C86"),
                .accentOnAccent: ThemeColor(hex: "FFFFFF"),
                .codeBackground: ThemeColor(hex: "D5E8F0"),
                .codeForeground: ThemeColor(hex: "0F2A36"),
                .drawerBackground: ThemeColor(hex: "EEF6FA"),
                .drawerForeground: ThemeColor(hex: "0F2A36"),
                .drawerAccent: ThemeColor(hex: "0E7C86"),
                .secondaryLabel: ThemeColor(hex: "4A6B78"),
                .separator: ThemeColor(hex: "0F2A36", alpha: 0.12),
                .chipFill: ThemeColor(hex: "0E7C86", alpha: 0.10),
            ]),
            dark: ThemePalette(colors: [
                .chatBackground: ThemeColor(hex: "07161C"),
                .toolbarBackground: ThemeColor(hex: "07161C"),
                .toolbarForeground: ThemeColor(hex: "DDF2F6"),
                .userBubbleBackground: ThemeColor(hex: "134B56"),
                .userBubbleForeground: ThemeColor(hex: "DDF2F6"),
                .assistantBubbleBackground: ThemeColor(hex: "0D242C"),
                .assistantBubbleForeground: ThemeColor(hex: "DDF2F6"),
                .composerBackground: ThemeColor(hex: "000000", alpha: 0.50),
                .composerForeground: ThemeColor(hex: "E4F6F8"),
                .accent: ThemeColor(hex: "3EC6D2"),
                .accentOnAccent: ThemeColor(hex: "07161C"),
                .codeBackground: ThemeColor(hex: "000000", alpha: 0.55),
                .codeForeground: ThemeColor(hex: "C5E4EC"),
                .drawerBackground: ThemeColor(hex: "041014"),
                .drawerForeground: ThemeColor(hex: "DDF2F6"),
                .drawerAccent: ThemeColor(hex: "3EC6D2"),
                .secondaryLabel: ThemeColor(hex: "FFFFFF", alpha: 0.48),
                .separator: ThemeColor(hex: "FFFFFF", alpha: 0.10),
                .chipFill: ThemeColor(hex: "FFFFFF", alpha: 0.08),
            ]),
            background: ChatBackgroundConfig(
                kind: .gradient,
                solid: ThemeColor(hex: "0E7C86"),
                gradientStart: ThemeColor(hex: "D7F1F5"),
                gradientEnd: ThemeColor(hex: "F2F8FB"),
                imageFileName: nil,
                imageTransform: .identity,
                readability: .automatic
            )
        )
    }

    /// Map legacy accent raw values onto an accent ThemeColor pair (light/dark).
    static func accentColors(forLegacyAccent raw: String) -> (light: ThemeColor, dark: ThemeColor) {
        switch raw {
        case "teal":
            return (ThemeColor(hex: "0E837C"), ThemeColor(hex: "1AA39A"))
        case "cobalt":
            return (ThemeColor(hex: "2F4FC0"), ThemeColor(hex: "3E63DD"))
        case "emerald":
            return (ThemeColor(hex: "16A06A"), ThemeColor(hex: "46D39A"))
        case "slate":
            return (ThemeColor(hex: "47586A"), ThemeColor(hex: "5E7387"))
        default: // sky
            return (ThemeColor(hex: "1F6FA8"), ThemeColor(hex: "4AA3DE"))
        }
    }
}
