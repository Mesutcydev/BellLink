import Foundation

enum ContrastLevel: String, Sendable {
    case aaNormal = "AA (4.5:1)"
    case aaLarge = "AA Large (3:1)"
    case fail = "Below AA"
}

struct ContrastResult: Equatable, Sendable {
    var ratio: Double
    var level: ContrastLevel
    var passesAA: Bool { ratio >= 4.5 }
    var passesAALarge: Bool { ratio >= 3.0 }

    var summary: String {
        String(format: "%.2f:1 · %@", ratio, level.rawValue)
    }
}

enum ContrastEngine {
    /// WCAG 2.x contrast ratio between two opaque (or pre-composited) colors.
    static func ratio(_ a: ThemeColor, _ b: ThemeColor) -> Double {
        let l1 = a.relativeLuminance
        let l2 = b.relativeLuminance
        let lighter = max(l1, l2)
        let darker = min(l1, l2)
        return (lighter + 0.05) / (darker + 0.05)
    }

    static func evaluate(foreground: ThemeColor, background: ThemeColor) -> ContrastResult {
        let fg = foreground.a < 0.999 ? foreground.blended(over: background) : foreground
        let bg = background.a < 0.999 ? background.blended(over: ThemeColor(hex: "FFFFFF")) : background
        let r = ratio(fg.withAlpha(1), bg.withAlpha(1))
        let level: ContrastLevel
        if r >= 4.5 { level = .aaNormal }
        else if r >= 3.0 { level = .aaLarge }
        else { level = .fail }
        return ContrastResult(ratio: r, level: level)
    }

    /// Suggest a foreground that meets AA against `background`, preserving hue when possible.
    static func recommendedForeground(
        for background: ThemeColor,
        preferring current: ThemeColor,
        targetRatio: Double = 4.5
    ) -> ThemeColor {
        let light = ThemeColor(hex: "FFFFFF")
        let dark = ThemeColor(hex: "111111")
        let lightResult = evaluate(foreground: light, background: background)
        let darkResult = evaluate(foreground: dark, background: background)
        let preferLight = current.relativeLuminance > 0.5

        if preferLight, lightResult.ratio >= targetRatio { return light }
        if !preferLight, darkResult.ratio >= targetRatio { return dark }
        if lightResult.ratio >= darkResult.ratio { return light }
        return dark
    }

    /// Nudge accent luminance until it contrasts with `against` at AA Large (3:1) when possible.
    static func recommendedAccent(current: ThemeColor, against: ThemeColor) -> ThemeColor {
        if evaluate(foreground: current, background: against).passesAALarge {
            return current
        }
        var best = current
        var bestRatio = evaluate(foreground: current, background: against).ratio
        for step in stride(from: -0.45, through: 0.45, by: 0.05) {
            let candidate = ThemeColor(
                r: clamp01(current.r + step),
                g: clamp01(current.g + step),
                b: clamp01(current.b + step),
                a: current.a
            )
            let r = evaluate(foreground: candidate, background: against).ratio
            if r > bestRatio {
                bestRatio = r
                best = candidate
            }
            if r >= 3.0 { return candidate }
        }
        return best
    }

    private static func clamp01(_ v: Double) -> Double { min(max(v, 0), 1) }
}
