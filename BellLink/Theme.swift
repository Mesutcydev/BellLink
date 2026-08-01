import Foundation
import SwiftUI

extension Color {
    init(hex: String) {
        let s = hex.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        var v: UInt64 = 0
        guard !s.isEmpty, Scanner(string: s).scanHexInt64(&v) else {
            self = .clear
            return
        }
        self.init(red: Double((v >> 16) & 0xFF) / 255,
                  green: Double((v >> 8) & 0xFF) / 255,
                  blue: Double(v & 0xFF) / 255)
    }

    init(light: String, dark: String) {
        #if os(iOS)
        self = Color(UIColor { trait in
            UIColor(Color(hex: trait.userInterfaceStyle == .dark ? dark : light))
        })
        #else
        self = Color(NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSColor(Color(hex: isDark ? dark : light))
        })
        #endif
    }

    /// Dynamic color backed by the theme engine's light/dark semantic values.
    /// Keeping this beside the legacy hex initializer lets older Bell Link
    /// surfaces consume the same AppTheme palette as newer environment-driven
    /// views.
    init(light: ThemeColor, dark: ThemeColor) {
        #if os(iOS)
        self = Color(UIColor { trait in
            UIColor((trait.userInterfaceStyle == .dark ? dark : light).color)
        })
        #else
        self = Color(NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSColor((isDark ? dark : light).color)
        })
        #endif
    }
}

extension Font {
    static func display(_ size: CGFloat, _ weight: Weight = .heavy) -> Font {
        .system(size: size, weight: weight)
    }

    static func ui(_ size: CGFloat, _ weight: Weight = .regular) -> Font {
        .system(size: size, weight: weight)
    }

    static func mono(_ size: CGFloat, _ weight: Weight = .medium) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}

enum ThemeMode: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// Compatibility bridge for older views that still read `Theme.*` statics.
/// The lock keeps palette snapshots safe while the root theme manager publishes
/// a new draft or applied theme on the main actor.
enum ThemeRuntime {
    private static let lock = NSLock()
    private static var activeTheme = ThemePresets.bellLink

    static func update(_ theme: AppTheme) {
        lock.lock()
        activeTheme = theme
        lock.unlock()
    }

    static func color(for role: ThemeRole) -> Color {
        let pair = palettePair(for: role)
        return Color(light: pair.light, dark: pair.dark)
    }

    static func layered(_ overlay: ThemeRole, over base: ThemeRole) -> Color {
        let overlayPair = palettePair(for: overlay)
        let basePair = palettePair(for: base)
        return Color(
            light: overlayPair.light.blended(over: basePair.light),
            dark: overlayPair.dark.blended(over: basePair.dark)
        )
    }

    private static func palettePair(for role: ThemeRole) -> (light: ThemeColor, dark: ThemeColor) {
        lock.lock()
        let theme = activeTheme
        lock.unlock()
        return (theme.light[role], theme.dark[role])
    }
}

enum Theme {
    static let appDisplayName = "Bell Link"
    /// Compact nav title for constrained toolbars.
    static let appShortName = "Bell Link"
    /// One-line product promise for onboarding and About.
    static let appTagline = "The intelligent BYOK AI client for Mac"

    enum Spacing {
        static let xxs: CGFloat = 4
        static let xs: CGFloat = 8
        static let sm: CGFloat = 12
        static let md: CGFloat = 16
        static let lg: CGFloat = 20
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 28
    }

    enum Radius {
        /// Compact fields / icon controls.
        static let control: CGFloat = 9
        /// Interactive cards and rows.
        static let card: CGFloat = 14
        /// Grouped settings surfaces.
        static let panel: CGFloat = 16
        /// Floating composer surface.
        static let composer: CGFloat = 22
    }

    enum Typography {
        static let screenTitle = Font.headline.weight(.semibold)
        static let heroTitle = Font.system(.title2, design: .default, weight: .semibold)
        static let sectionEyebrow = Font.caption.weight(.semibold)
        static let cardTitle = Font.headline
        static let body = Font.body
        static let secondaryBody = Font.subheadline
        static let caption = Font.caption
        static let buttonLabel = Font.body.weight(.semibold)
    }

    /// Warm pepper yellow — the identity color, reserved for brand and semantic emphasis.
    static let brandYellow = Color(light: "F4C542", dark: "FFD45B")
    static let brandYellowStrong = Color(light: "DEA91E", dark: "E7B438")
    /// Quiet warm hover/selection wash. Keep this dark value near graphite so
    /// brand yellow remains an accent instead of turning whole cards amber.
    static let brandYellowSoft = Color(light: "FFF4C7", dark: "2A291F")
    static let brandYellowHighlight = Color(light: "FFE98A", dark: "FFE98A")
    static let brandStem = Color(light: "438A57", dark: "65A776")
    static let softPeriwinkle = Color(light: "8179D8", dark: "8E89D7")
    static let softSky = Color(light: "5C8FD9", dark: "78A9E7")
    static let softSage = Color(light: "6E9B7A", dark: "78A786")
    static let warmCanvas = Color(light: "F7F7F4", dark: "111214")
    static let secondaryWarmCanvas = Color(light: "F2F2EF", dark: "161719")
    static let primaryText = Color(light: "1D1D1F", dark: "F5F5F7")
    static let secondaryText = Color(light: "69696F", dark: "A5A5AC")
    static let tertiaryText = Color(light: "96969D", dark: "73737B")
    static let primaryActionFill = Color(light: "1D1D1F", dark: "FFD45B")
    static let primaryActionForeground = Color(light: "FFFFFF", dark: "17181A")
    /// Semantic accent used by legacy/static surfaces. The theme manager keeps
    /// this bridge synchronized so presets and custom colors do not fall back to
    /// Bell Link blue outside the chat view.
    static var interactive: Color { ThemeRuntime.color(for: .accent) }
    static var interactivePressed: Color { ThemeRuntime.color(for: .accent).opacity(0.82) }
    /// Ink / graphite for outlines and motif connectors.
    static let ink = Color(light: "1D1D1F", dark: "F5F5F7")

    enum Accent: String, CaseIterable, Identifiable {
        case teal, sky, cobalt, emerald, slate
        var id: String { rawValue }
        var name: String { rawValue.capitalized }

        var base: Color {
            switch self {
            case .teal: return Color(light: "0E837C", dark: "1AA39A")
            case .sky: return interactive
            case .cobalt: return Color(light: "2F4FC0", dark: "3E63DD")
            case .emerald: return Color(light: "16A06A", dark: "46D39A")
            case .slate: return Color(light: "47586A", dark: "5E7387")
            }
        }

        var hi: Color {
            switch self {
            case .teal: return Color(light: "14A39A", dark: "3BC4BA")
            case .sky: return interactivePressed
            case .cobalt: return Color(light: "4A6BE0", dark: "5B7AEE")
            case .emerald: return Color(light: "28B87E", dark: "5EE0B0")
            case .slate: return Color(light: "5E7387", dark: "7A90A4")
            }
        }
    }

    static var accent: Accent {
        get { Accent(rawValue: UserDefaults.standard.string(forKey: "accentColor") ?? Accent.sky.rawValue) ?? .sky }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "accentColor") }
    }

    /// Functional tint for buttons/links.
    static var brand: Color { interactive }
    static var brandEnd: Color { interactivePressed }

    static var brandGradient: LinearGradient {
        LinearGradient(colors: [brand, brandEnd], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static let ok = Color(light: "16A06A", dark: "46D39A")
    static let danger = Color(light: "C0392B", dark: "FF6B6B")
    static let t2 = Color.secondary
    /// Translucent chip — prefer over solid system grey fills.
    static var chip: Color { ThemeRuntime.color(for: .chipFill) }
    static var hairline: Color { ThemeRuntime.color(for: .separator) }
    static var glassBorder: Color { ThemeRuntime.color(for: .separator) }

    // MARK: Response action bar — glass, not solid tertiary grey

    enum ResponseAction {
        static var surface: Color { ThemeRuntime.color(for: .toolbarBackground) }
        static var foreground: Color { ThemeRuntime.color(for: .toolbarForeground).opacity(0.48) }
        static var foregroundActive: Color { ThemeRuntime.color(for: .toolbarForeground).opacity(0.92) }
        static var border: Color { ThemeRuntime.color(for: .separator) }
        static var pressed: Color { ThemeRuntime.color(for: .chipFill) }
        static var listenActive: Color { ThemeRuntime.color(for: .chipFill) }
    }
    /// Main chat / modal canvas — semantic system background.
    static var canvas: Color { ThemeRuntime.color(for: .chatBackground) }
    static var secondaryCanvas: Color { ThemeRuntime.color(for: .toolbarBackground) }
    static var surface: Color { ThemeRuntime.layered(.chipFill, over: .chatBackground) }
    static var elevatedSurface: Color { ThemeRuntime.color(for: .composerBackground) }
    static var groupedCanvas: Color { ThemeRuntime.color(for: .drawerBackground) }
    static var graphite: Color { ThemeRuntime.color(for: .codeBackground) }
    static var composerFill: Color { ThemeRuntime.color(for: .composerBackground) }
    static var headerFill: Color { ThemeRuntime.color(for: .toolbarBackground) }
    /// Hairline used around grouped cards so their edges remain legible in both appearances.
    static var cardBorder: Color { ThemeRuntime.color(for: .separator) }
    /// Subtle brand wash for secondary-screen backgrounds.
    static var brandWash: Color { ThemeRuntime.color(for: .accent).opacity(0.12) }

    static let spring = Animation.spring(response: 0.28, dampingFraction: 0.86)
    static let snappy = Animation.spring(response: 0.24, dampingFraction: 0.88)
    static let drawerSpring = Animation.interactiveSpring(response: 0.32, dampingFraction: 0.82, blendDuration: 0.18)
}

/// Quiet, scheme-aware canvas shared by settings, pickers, and detail screens.
/// The glow carries the Bell Link sky accent without tinting functional content.
struct BellBrandBackdrop: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ZStack {
            Theme.groupedCanvas
            if !reduceTransparency {
                RadialGradient(
                    colors: [Theme.brandWash.opacity(0.42), .clear],
                    center: .topTrailing,
                    startRadius: 12,
                    endRadius: 360
                )
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

struct TypingIndicator: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase = false

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { i in
                Circle()
                    .fill(Theme.brandGradient)
                    .frame(width: 6, height: 6)
                    .offset(y: (phase && !reduceMotion) ? -3 : 0)
                    .animation(
                        reduceMotion ? nil : .easeInOut(duration: 0.5).repeatForever().delay(Double(i) * 0.15),
                        value: phase
                    )
            }
        }
        .onAppear { phase = true }
    }
}

struct PulsingDot: View {
    var color: Color
    var active: Bool
    private let period: Double = 1.4

    var body: some View {
        ZStack {
            if active {
                TimelineView(.animation) { tl in
                    let p = tl.date.timeIntervalSinceReferenceDate
                        .truncatingRemainder(dividingBy: period) / period
                    Circle()
                        .stroke(color.opacity(0.5), lineWidth: 2)
                        .frame(width: 8, height: 8)
                        .scaleEffect(1 + p * 1.4)
                        .opacity(0.8 * (1 - p))
                }
            }
            Circle().fill(color).frame(width: 8, height: 8)
                .shadow(color: color.opacity(0.7), radius: active ? 4 : 0)
        }
    }
}
