import SwiftUI

/// Layered chat background. Uses the cached `UIImage` from ResolvedTheme so drawer
/// progress never re-decodes image data.
struct ChatBackgroundView: View {
    let theme: ResolvedTheme
    /// History drawer should pass `false` so chat photos never paint under the drawer.
    var includeImage: Bool = true
    /// Theme previews resolve their own appearance independently of the host screen.
    var colorSchemeOverride: ColorScheme? = nil
    @Environment(\.colorScheme) private var environmentColorScheme

    private var activeColorScheme: ColorScheme {
        colorSchemeOverride ?? environmentColorScheme
    }

    var body: some View {
        let config = theme.backgroundConfig
        ZStack {
            theme.chatBackground
            fillLayer(config)
            readabilityOverlay(config)
        }
        .ignoresSafeArea()
        // Decorative only — never intercept composer or transcript taps.
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func fillLayer(_ config: ChatBackgroundConfig) -> some View {
        switch config.kind {
        case .none:
            EmptyView()
        case .solid:
            config.solid.color
        case .gradient:
            // Static gradient only (no animated mesh).
            LinearGradient(
                colors: [config.gradientStart.color, config.gradientEnd.color],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .image:
            if includeImage, let image = theme.backgroundImage {
                GeometryReader { geo in
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .scaleEffect(config.imageTransform.scale)
                        .offset(
                            x: config.imageTransform.offsetX * geo.size.width * 0.35,
                            y: config.imageTransform.offsetY * geo.size.height * 0.35
                        )
                        .clipped()
                }
                .allowsHitTesting(false)
            } else {
                config.solid.color.opacity(0.35)
            }
        }
    }

    @ViewBuilder
    private func readabilityOverlay(_ config: ChatBackgroundConfig) -> some View {
        let mode = resolvedReadability(config)
        switch mode {
        case .off, .automatic:
            EmptyView()
        case .dim:
            if Self.prefersLightScrim(in: activeColorScheme) {
                // Black dimming turns light themes gray and lowers the contrast
                // of dark labels. Wash detailed artwork toward the canvas instead.
                LinearGradient(
                    colors: [
                        Color.white.opacity(theme.reduceTransparency ? 0.90 : 0.78),
                        Color.white.opacity(theme.reduceTransparency ? 0.86 : 0.70),
                        Color.white.opacity(theme.reduceTransparency ? 0.92 : 0.84),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            } else {
                Color.black.opacity(theme.reduceTransparency ? 0.48 : 0.32)
            }
        case .lightScrim:
            LinearGradient(
                colors: [
                    Color.white.opacity(theme.reduceTransparency ? 0.90 : 0.78),
                    Color.white.opacity(theme.reduceTransparency ? 0.86 : 0.70),
                    Color.white.opacity(theme.reduceTransparency ? 0.92 : 0.84),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        case .darkScrim:
            // Stronger bottom isolation so theme art does not read through composer/code.
            LinearGradient(
                colors: [
                    Color.black.opacity(theme.reduceTransparency ? 0.62 : 0.46),
                    Color.black.opacity(theme.reduceTransparency ? 0.52 : 0.36),
                    Color.black.opacity(theme.reduceTransparency ? 0.68 : 0.55),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    private func resolvedReadability(_ config: ChatBackgroundConfig) -> ChatReadabilityMode {
        if config.readability != .automatic { return config.readability }
        guard config.kind == .image else { return .off }
        return Self.prefersLightScrim(in: activeColorScheme) ? .lightScrim : .darkScrim
    }

    static func prefersLightScrim(in colorScheme: ColorScheme) -> Bool {
        colorScheme == .light
    }
}
