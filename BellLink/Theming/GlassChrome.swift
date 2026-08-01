import SwiftUI

/// Shared black-tinted glass language for floating chrome (composer, response actions).
/// Composer always uses the dark glass recipe so it reads as one morphing surface
/// over artwork — never a flat mid-grey panel.
enum GlassChrome {
    // MARK: Composer surface (always dark glass)

    static func composerTint(reduceTransparency: Bool) -> Color {
        Color.black.opacity(reduceTransparency ? 0.92 : 0.52)
    }

    static let composerBorder = Color.white.opacity(0.10)
    static let composerTopHighlight = Color.white.opacity(0.06)
    static let composerShadow = Color.black.opacity(0.38)
    static let shadowRadius: CGFloat = 22
    static let shadowY: CGFloat = 10

    // MARK: Controls on dark glass

    static let controlFill = Color.white.opacity(0.075)
    static let controlStroke = Color.white.opacity(0.055)

    // MARK: Text on dark glass

    static let ink = Color.white.opacity(0.94)
    static let placeholder = Color.white.opacity(0.38)
    static let label = Color.white.opacity(0.82)
    static let meta = Color.white.opacity(0.48)

    // MARK: Accent

    /// Pepper yellow — only accent for enabled send.
    static let pepperYellow = Color(red: 1.0, green: 0.82, blue: 0.20)
    static let pepperOnYellow = Color.black.opacity(0.92)

    // MARK: Scheme-aware helpers (chips, code, non-composer chrome)

    static func tint(for scheme: ColorScheme, reduceTransparency: Bool) -> Color {
        if reduceTransparency {
            return scheme == .dark ? Color.black.opacity(0.92) : Color.white.opacity(0.96)
        }
        return scheme == .dark ? Color.black.opacity(0.48) : Color.white.opacity(0.22)
    }

    static func border(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.08)
    }

    static func chipFill(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.06)
    }

    static func primaryText(for scheme: ColorScheme) -> Color {
        scheme == .dark ? ink : Color.black.opacity(0.90)
    }

    static func tertiaryText(for scheme: ColorScheme) -> Color {
        scheme == .dark ? meta : Color.black.opacity(0.42)
    }
}
