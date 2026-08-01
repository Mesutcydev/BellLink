import SwiftUI

/// Fully resolved colors for the current appearance + accessibility traits.
struct ResolvedTheme {
    var chatBackground: Color
    var toolbarBackground: Color
    var toolbarForeground: Color
    var userBubbleBackground: Color
    var userBubbleForeground: Color
    var assistantBubbleBackground: Color
    var assistantBubbleForeground: Color
    var composerBackground: Color
    var composerForeground: Color
    var accent: Color
    var accentOnAccent: Color
    var codeBackground: Color
    var codeForeground: Color
    var drawerBackground: Color
    var drawerForeground: Color
    var drawerAccent: Color
    var secondaryLabel: Color
    var separator: Color
    var chipFill: Color
    var backgroundConfig: ChatBackgroundConfig
    /// Cached display image for chat background — stable across drawer frames.
    var backgroundImage: UIImage?
    var increaseContrast: Bool
    var reduceTransparency: Bool

    static let fallback = ResolvedTheme(
        from: .default,
        dark: false,
        increaseContrast: false,
        reduceTransparency: false,
        backgroundImage: nil
    )

    init(
        from theme: AppTheme,
        dark: Bool,
        increaseContrast: Bool,
        reduceTransparency: Bool,
        backgroundImage: UIImage?
    ) {
        let p = theme.palette(forDark: dark)
        func c(_ role: ThemeRole) -> Color {
            var color = p[role]
            if increaseContrast {
                color = Self.boostContrast(color, role: role, palette: p, dark: dark)
            }
            if reduceTransparency, color.a < 0.99 {
                // Collapse translucent fills onto opaque chat/drawer surfaces.
                let baseRole: ThemeRole = (role == .drawerBackground || role == .drawerForeground || role == .drawerAccent)
                    ? .drawerBackground : .chatBackground
                let base = p[baseRole]
                color = color.blended(over: base.withAlpha(1)).withAlpha(1)
            }
            return color.color
        }

        self.chatBackground = c(.chatBackground)
        self.toolbarBackground = c(.toolbarBackground)
        self.toolbarForeground = c(.toolbarForeground)
        self.userBubbleBackground = c(.userBubbleBackground)
        self.userBubbleForeground = c(.userBubbleForeground)
        self.assistantBubbleBackground = c(.assistantBubbleBackground)
        self.assistantBubbleForeground = c(.assistantBubbleForeground)
        self.composerBackground = c(.composerBackground)
        self.composerForeground = c(.composerForeground)
        self.accent = c(.accent)
        self.accentOnAccent = c(.accentOnAccent)
        self.codeBackground = c(.codeBackground)
        self.codeForeground = c(.codeForeground)
        self.drawerBackground = c(.drawerBackground)
        self.drawerForeground = c(.drawerForeground)
        self.drawerAccent = c(.drawerAccent)
        self.secondaryLabel = c(.secondaryLabel)
        self.separator = c(.separator)
        self.chipFill = c(.chipFill)
        self.backgroundConfig = theme.background
        self.backgroundImage = backgroundImage
        self.increaseContrast = increaseContrast
        self.reduceTransparency = reduceTransparency
    }

    private static func boostContrast(
        _ color: ThemeColor,
        role: ThemeRole,
        palette: ThemePalette,
        dark: Bool
    ) -> ThemeColor {
        switch role {
        case .userBubbleForeground, .assistantBubbleForeground, .composerForeground,
             .toolbarForeground, .drawerForeground, .codeForeground, .secondaryLabel:
            let bgRole: ThemeRole
            switch role {
            case .userBubbleForeground: bgRole = .userBubbleBackground
            case .assistantBubbleForeground: bgRole = .assistantBubbleBackground
            case .composerForeground: bgRole = .composerBackground
            case .drawerForeground: bgRole = .drawerBackground
            case .codeForeground: bgRole = .codeBackground
            case .toolbarForeground: bgRole = .toolbarBackground
            default: bgRole = .chatBackground
            }
            var bg = palette[bgRole]
            if bg.a < 0.99 { bg = bg.blended(over: palette[.chatBackground]) }
            let result = ContrastEngine.evaluate(foreground: color, background: bg)
            if result.passesAA { return color.withAlpha(1) }
            return ContrastEngine.recommendedForeground(for: bg, preferring: color)
        case .accent, .drawerAccent:
            return ContrastEngine.recommendedAccent(current: color, against: palette[.chatBackground])
        case .separator:
            return color.withAlpha(min(1, color.a + 0.25))
        default:
            return color.a < 0.99 ? color.withAlpha(min(1, color.a + 0.2)) : color
        }
    }
}

private struct ResolvedThemeKey: EnvironmentKey {
    static let defaultValue = ResolvedTheme.fallback
}

extension EnvironmentValues {
    var resolvedTheme: ResolvedTheme {
        get { self[ResolvedThemeKey.self] }
        set { self[ResolvedThemeKey.self] = newValue }
    }
}

extension View {
    func resolvedTheme(_ theme: ResolvedTheme) -> some View {
        environment(\.resolvedTheme, theme)
    }
}
