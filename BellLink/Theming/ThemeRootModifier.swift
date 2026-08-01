import SwiftUI

/// Boots ThemeManager, migrates legacy prefs, and injects `ResolvedTheme`.
struct ThemeRootModifier: ViewModifier {
    @ObservedObject var manager: ThemeManager
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // Increased Contrast is exposed via UITraitCollection; bridge with environment when available.
    private var increaseContrast: Bool {
        #if os(iOS)
        UIAccessibility.isDarkerSystemColorsEnabled
            || legibilityWeight == .bold
            || differentiateWithoutColor
        #else
        legibilityWeight == .bold || differentiateWithoutColor
        #endif
    }

    func body(content: Content) -> some View {
        let resolved = manager.resolve(
            colorScheme: colorScheme,
            increaseContrast: increaseContrast,
            reduceTransparency: reduceTransparency
        )
        content
            .resolvedTheme(resolved)
            .preferredColorScheme(manager.appearanceMode.colorScheme)
            .tint(resolved.accent)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: manager.appliedTheme)
            .task {
                await manager.bootstrap()
            }
    }
}

extension View {
    func withThemeManager(_ manager: ThemeManager) -> some View {
        modifier(ThemeRootModifier(manager: manager))
    }

    @MainActor
    func withThemeManager() -> some View {
        withThemeManager(.shared)
    }
}
