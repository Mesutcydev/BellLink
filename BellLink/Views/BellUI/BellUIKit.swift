import SwiftUI

#if os(macOS)
import AppKit
#endif

// MARK: - Design tokens (secondary screens)

enum BellUI {
    enum Space {
        static let micro: CGFloat = 4
        static let compact: CGFloat = 8
        /// Gap between interactive items (10–14).
        static let item: CGFloat = 12
        static let row: CGFloat = 12
        /// Internal padding inside L2/L3 surfaces (16–18).
        static let padding: CGFloat = 16
        static let standard: CGFloat = 16
        /// Horizontal screen inset (~20).
        static let inset: CGFloat = 20
        /// Section-to-section gap (26–32).
        static let section: CGFloat = 28
        static let major: CGFloat = 28
    }

    enum Radius {
        static let badge: CGFloat = 6
        static let control: CGFloat = 9
        /// L3 interactive item (~14–18).
        static let item: CGFloat = 12
        static let group: CGFloat = 12
        /// L2 section surface (~20–24).
        static let section: CGFloat = 16
        static let panel: CGFloat = 16
    }

    /// Compact selectable row target (still ≥ 44 pt with padding).
    static let rowMinHeight: CGFloat = 52
}

// MARK: - List screen shell

extension View {
    /// Standard secondary-screen chrome: brand canvas, semantic cards, inline title.
    func bellListScreen(title: String) -> some View {
        self
            .scrollContentBackground(.hidden)
            .background(Theme.canvas)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            #if os(macOS)
            .toolbarBackground(.ultraThinMaterial, for: .windowToolbar)
            #else
            .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
            #endif
            .tint(Theme.interactive)
    }

    /// Form counterpart to `bellListScreen`; keeps every settings destination on-brand.
    func bellFormScreen(title: String) -> some View {
        self
            .scrollContentBackground(.hidden)
            .background(Theme.canvas)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            #if os(macOS)
            .toolbarBackground(.ultraThinMaterial, for: .windowToolbar)
            #else
            .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
            #endif
            .tint(Theme.interactive)
    }
}

extension ToolbarContent {
    /// Prefer plain toolbar text over iOS 26+ liquid-glass capsules.
    @ToolbarContentBuilder
    func bellPlainToolbarBackground() -> some ToolbarContent {
        if #available(iOS 26.0, macOS 26.0, *) {
            self.sharedBackgroundVisibility(.hidden)
        } else {
            self
        }
    }
}

/// Shared translucent chrome for custom headers and footers. The theme tint is
/// deliberately layered below the material so custom palettes remain visible
/// without turning the bar into a flat opaque block.
struct BellGlassBarBackground: View {
    let tint: Color
    let separator: Color
    var tintOpacity: Double = 0.28
    var reduceTransparency = false
    var separatorEdge: SeparatorEdge = .bottom

    enum SeparatorEdge {
        case top
        case bottom
    }

    var body: some View {
        ZStack {
            if reduceTransparency {
                Rectangle().fill(tint)
            } else {
                Rectangle().fill(.ultraThinMaterial)
                Rectangle().fill(tint.opacity(tintOpacity))
            }
        }
        .overlay(alignment: separatorEdge == .top ? .top : .bottom) {
            Rectangle()
                .fill(separator.opacity(reduceTransparency ? 0.9 : 0.72))
                .frame(height: 0.5)
        }
    }
}

/// Titlebar glass that samples the desktop and other windows behind the app.
/// `.ultraThinMaterial` alone only samples Bell Link's own opaque canvas, so it
/// can look translucent while still hiding the desktop completely.
struct BellTitlebarGlassBackground: View {
    let tint: Color
    let separator: Color
    var tintOpacity: Double = 0.10
    var reduceTransparency = false
    var separatorEdge: BellGlassBarBackground.SeparatorEdge = .bottom

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            #if os(macOS)
            BellBehindWindowMaterial()
                .opacity(reduceTransparency ? 0 : 1)
            #else
            Rectangle()
                .fill(.ultraThinMaterial)
                .opacity(reduceTransparency ? 0 : 1)
            #endif

            if reduceTransparency {
                Rectangle().fill(tint)
            } else {
                Rectangle().fill(tint.opacity(tintOpacity * 0.42))
                LinearGradient(
                    colors: [
                        Color.white.opacity(colorScheme == .dark ? 0.05 : 0.10),
                        Color.clear
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        }
        .overlay(alignment: separatorEdge == .top ? .top : .bottom) {
            Rectangle()
                .fill(separator.opacity(reduceTransparency ? 0.75 : 0.34))
                .frame(height: 0.5)
        }
        .ignoresSafeArea(edges: .top)
    }
}

#if os(macOS)
private struct BellBehindWindowMaterial: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        configure(view)
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        configure(nsView)
    }

    private func configure(_ view: NSVisualEffectView) {
        view.material = .titlebar
        view.blendingMode = .behindWindow
        view.state = .active
        view.alphaValue = 0.82
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.clear.cgColor
    }
}
#endif

enum BellSurfaceVariant: Equatable {
    case canvas
    case sidebar
    case flat
    case raised
    case interactive
    case selected
    case floating
    case callout
}

/// Semantic surface treatment used by cards, grouped settings, and callouts.
/// It keeps hierarchy in the fill and highlight rather than relying on heavy borders.
struct BellSurfaceModifier: ViewModifier {
    let variant: BellSurfaceVariant
    let cornerRadius: CGFloat
    let tint: Color?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.resolvedTheme) private var theme

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    }

    func body(content: Content) -> some View {
        content
            .background { shape.fill(surfaceFill) }
            .overlay {
                if variant != .canvas {
                    shape.strokeBorder(borderColor, lineWidth: 0.75)
                }
            }
            .overlay {
                if variant != .canvas && !reduceTransparency {
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(colorScheme == .dark ? 0.09 : 0.72),
                                Color.white.opacity(0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.55
                    )
                }
            }
            .shadow(color: shadowColor, radius: shadowRadius, x: 0, y: shadowY)
    }

    private var surfaceFill: Color {
        switch variant {
        case .canvas:
            return .clear
        case .sidebar:
            return theme.drawerBackground
        case .flat:
            return theme.chipFill
        case .raised:
            return theme.composerBackground
        case .interactive:
            return tint ?? theme.chipFill
        case .selected:
            return tint ?? theme.accent.opacity(colorScheme == .dark ? 0.18 : 0.12)
        case .floating:
            return theme.composerBackground
        case .callout:
            return tint ?? theme.chipFill
        }
    }

    private var borderColor: Color {
        switch variant {
        case .selected:
            return theme.accent.opacity(colorScheme == .dark ? 0.34 : 0.30)
        case .canvas:
            return .clear
        default:
            return theme.separator.opacity(reduceTransparency ? 1 : 0.86)
        }
    }

    private var shadowColor: Color {
        switch variant {
        case .raised, .floating:
            return Color.black.opacity(colorScheme == .dark ? 0.22 : 0.055)
        default:
            return .clear
        }
    }

    private var shadowRadius: CGFloat {
        switch variant {
        case .floating: return 18
        case .raised: return 14
        default: return 0
        }
    }

    private var shadowY: CGFloat {
        switch variant {
        case .floating: return 8
        case .raised: return 4
        default: return 0
        }
    }
}

extension View {
    func bellSurface(
        _ variant: BellSurfaceVariant,
        cornerRadius: CGFloat = Theme.Radius.card,
        tint: Color? = nil
    ) -> some View {
        modifier(BellSurfaceModifier(variant: variant, cornerRadius: cornerRadius, tint: tint))
    }
}

/// Shared 32-point toolbar control treatment for the custom macOS chrome.
struct BellToolbarIconButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        BellToolbarIconButtonBody(configuration: configuration)
    }
}

private struct BellToolbarIconButtonBody: View {
    let configuration: ButtonStyle.Configuration
    @Environment(\.resolvedTheme) private var theme
    @State private var isHovered = false

    var body: some View {
        configuration.label
            .foregroundStyle(theme.toolbarForeground)
            .frame(width: 32, height: 32)
            .background(
                (configuration.isPressed
                    ? theme.chipFill.opacity(1.55)
                    : (isHovered ? theme.chipFill : .clear)),
                in: RoundedRectangle(cornerRadius: 9, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(
                        theme.separator.opacity(isHovered || configuration.isPressed ? 0.95 : 0.45),
                        lineWidth: 0.7
                    )
            }
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.12), value: isHovered)
            .onHover { hovering in
                isHovered = hovering
            }
    }
}

#if os(macOS)
/// Custom traffic lights for the titlebar-less glass window. Keeping these in
/// SwiftUI makes their hit targets, labels, and hover state match the rest of
/// the custom chrome while delegating the actual window actions to AppKit.
struct BellWindowControls: View {
    @State private var hoveredControl: Control?

    var body: some View {
        HStack(spacing: 7) {
            control(.close)
            control(.minimize)
            control(.zoom)
        }
        .frame(height: 36)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Window controls")
    }

    private func control(_ control: Control) -> some View {
        Button {
            perform(control)
        } label: {
            ZStack {
                Circle()
                    .fill(control.color)
                if hoveredControl == control {
                    Image(systemName: control.symbol)
                        .font(.system(size: 7, weight: .bold))
                        .foregroundStyle(Color.black.opacity(0.72))
                }
            }
            .frame(width: 13, height: 13)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered in
            withAnimation(.easeOut(duration: 0.1)) {
                hoveredControl = isHovered ? control : nil
            }
        }
        .accessibilityLabel(control.label)
        .accessibilityIdentifier("window.\(control.rawValue)")
        .help(control.label)
    }

    private func perform(_ control: Control) {
        guard let window = NSApp.keyWindow ?? NSApp.mainWindow else { return }
        switch control {
        case .close:
            window.performClose(nil)
        case .minimize:
            window.performMiniaturize(nil)
        case .zoom:
            window.performZoom(nil)
        }
    }

    private enum Control: String, CaseIterable, Hashable {
        case close, minimize, zoom

        var label: String {
            switch self {
            case .close: return "Close window"
            case .minimize: return "Minimize window"
            case .zoom: return "Enter full screen"
            }
        }

        var symbol: String {
            switch self {
            case .close: return "xmark"
            case .minimize: return "minus"
            case .zoom: return "plus"
            }
        }

        var color: Color {
            switch self {
            case .close: return Color(red: 1.0, green: 0.37, blue: 0.34)
            case .minimize: return Color(red: 1.0, green: 0.74, blue: 0.18)
            case .zoom: return Color(red: 0.16, green: 0.78, blue: 0.25)
            }
        }
    }
}
#endif

// MARK: - Section header

struct BellSectionHeader: View {
    let title: String
    var trailing: String? = nil
    var trailingProminent: Bool = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: BellUI.Space.compact) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
                .tracking(0.5)
            Spacer(minLength: 8)
            if let trailing {
                Text(trailing)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(trailingProminent ? Theme.interactive : .secondary)
                    .textCase(.none)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Compact identity header for top-level modal and settings screens.
struct BellScreenIdentityHeader: View {
    let title: String
    let subtitle: String
    var systemImage: String = "bell.and.waves.left.and.right.fill"

    var body: some View {
        HStack(alignment: .center, spacing: BellUI.Space.item) {
            Image(systemName: systemImage)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Theme.interactive)
                .frame(width: 40, height: 40)
                .background(Theme.interactive.opacity(0.11), in: RoundedRectangle(
                    cornerRadius: BellUI.Radius.control,
                    style: .continuous
                ))

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Footer

struct BellFooterText: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Navigation row

struct BellNavigationRow: View {
    let title: String
    var subtitle: String? = nil
    var value: String? = nil
    var systemImage: String? = nil
    var valueTint: Color = .secondary
    /// Set false inside `NavigationLink` — the system already draws a chevron.
    var showsChevron: Bool = true

    var body: some View {
        HStack(alignment: .center, spacing: BellUI.Space.row) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Theme.interactive)
                    .frame(width: 26, alignment: .center)
                    .accessibilityHidden(true)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: BellUI.Space.compact)

            if let value, !value.isEmpty {
                Text(value)
                    .font(.subheadline)
                    .foregroundStyle(valueTint)
                    .lineLimit(1)
            }

            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .frame(minHeight: BellUI.rowMinHeight - 12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Toggle row

struct BellToggleRow: View {
    let title: String
    var subtitle: String? = nil
    @Binding var isOn: Bool
    var disabled: Bool = false

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body)
                    .foregroundStyle(.primary)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .tint(Theme.interactive)
        .disabled(disabled)
        .frame(minHeight: BellUI.rowMinHeight - 12)
    }
}

// MARK: - Status row (non-navigating)

struct BellStatusRow: View {
    let title: String
    var subtitle: String? = nil
    var status: String
    var systemImage: String? = nil
    var statusTint: Color = .secondary

    var body: some View {
        HStack(alignment: .center, spacing: BellUI.Space.row) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Theme.interactive)
                    .frame(width: 26, alignment: .center)
                    .accessibilityHidden(true)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body)
                    .foregroundStyle(.primary)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: BellUI.Space.compact)

            Text(status)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(statusTint)
        }
        .frame(minHeight: BellUI.rowMinHeight - 12)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Model row (legacy Settings / misc)

struct BellModelRow: View {
    let title: String
    let subtitle: String
    var selected: Bool = false
    var needsSetup: Bool = false
    var unavailable: Bool = false
    var showsMemory: Bool = false

    var body: some View {
        HStack(alignment: .center, spacing: BellUI.Space.row) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body.weight(selected ? .semibold : .regular))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: BellUI.Space.compact)

            if showsMemory {
                Image(systemName: "brain.head.profile")
                    .font(.caption)
                    .foregroundStyle(Theme.interactive)
                    .accessibilityLabel("Has instructions")
            }

            if needsSetup {
                Image(systemName: "key.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("API key required")
            } else if unavailable {
                Image(systemName: "lock.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Unavailable")
            } else if selected {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Theme.interactive)
                    .accessibilityLabel("Selected")
            }
        }
        .frame(minHeight: BellUI.rowMinHeight - 12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Compatibility alias

typealias SettingsDestinationLabel = BellNavigationRowCompat

struct BellNavigationRowCompat: View {
    let title: String
    var value: String? = nil
    var valueMultiline: Bool = false

    var body: some View {
        BellNavigationRow(
            title: title,
            subtitle: valueMultiline ? value : nil,
            value: valueMultiline ? nil : value,
            showsChevron: false
        )
    }
}
