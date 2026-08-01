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
}

extension Font {
    static func display(_ size: CGFloat, _ weight: Weight = .heavy) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }

    static func ui(_ size: CGFloat, _ weight: Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .rounded)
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
        /// Compact fields / chips (~12–14 pt).
        static let control: CGFloat = 12
        /// L3 interactive items (~14–18).
        static let card: CGFloat = 16
        /// L2 section surfaces (~20–24).
        static let panel: CGFloat = 22
        /// Floating glass composer surface.
        static let composer: CGFloat = 30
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

    /// Warm yellow — brand identity only (pepper art, tiny status marks). Never theme-tinted.
    static let brandYellow = Color(light: "F5C518", dark: "FFD54A")
    /// Cool sky blue — interactive fallback when ResolvedTheme is unavailable.
    /// Prefer `@Environment(\.resolvedTheme).accent` in chat chrome.
    static let interactive = Color(light: "1F6FA8", dark: "4AA3DE")
    static let interactivePressed = Color(light: "185A88", dark: "2F8BCB")
    /// Ink / graphite for outlines and motif connectors.
    static let ink = Color(light: "1C1C1E", dark: "E8E8EA")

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

    /// Functional tint for buttons/links (sky blue by default via accent).
    static var brand: Color { accent.base }
    static var brandEnd: Color { accent.hi }

    static var brandGradient: LinearGradient {
        LinearGradient(colors: [brand, brandEnd], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static let ok = Color(light: "16A06A", dark: "46D39A")
    static let danger = Color(light: "C0392B", dark: "FF6B6B")
    static let t2 = Color.secondary
    /// Translucent chip — prefer over solid system grey fills.
    static let chip = Color(light: "000000", dark: "FFFFFF").opacity(0.07)
    static let hairline = Color.primary.opacity(0.10)
    static let glassBorder = Color.white.opacity(0.10)

    // MARK: Response action bar — glass, not solid tertiary grey

    enum ResponseAction {
        static let surface = Color(light: "FFFFFF", dark: "000000")
        static let foreground = Color.primary.opacity(0.48)
        static let foregroundActive = Color.primary.opacity(0.92)
        static let border = Color.primary.opacity(0.10)
        static let pressed = Color.primary.opacity(0.08)
        static let listenActive = Color.primary.opacity(0.10)
    }
    /// Main chat / modal canvas — semantic system background.
    static let canvas = Color(uiColor: .systemBackground)
    static let secondaryCanvas = Color(uiColor: .systemBackground)
    static let surface = Color(uiColor: .secondarySystemGroupedBackground)
    static let elevatedSurface = Color(uiColor: .tertiarySystemFill)
    static let groupedCanvas = Color(uiColor: .systemGroupedBackground)
    static let graphite = Color(uiColor: .systemGray6)
    static let composerFill = Color(uiColor: .secondarySystemBackground)
    static let headerFill = Color(uiColor: .systemBackground)
    /// Hairline used around grouped cards so their edges remain legible in both appearances.
    static let cardBorder = Color.primary.opacity(0.075)
    /// Subtle brand wash for secondary-screen backgrounds.
    static let brandWash = Color(light: "DCEFFD", dark: "0A2638")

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
