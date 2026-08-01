import SwiftUI

/// Brand mark using the isolated yellow pepper (transparent plate — same in light and dark UI).
struct BellLinkBrandMark: View {
    enum Size {
        case compact
        case hero
        case standard
        case large

        var side: CGFloat {
            switch self {
            case .compact: return 24
            case .hero: return 70
            case .standard: return 56
            case .large: return 80
            }
        }
    }

    var size: Size = .standard
    /// Soft backing only when the source art needs separation from the canvas.
    var showsBacking: Bool = false
    /// Used by the home hero only; keeps the mark alive without making it busy.
    var animatesIdle: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isBreathing = false
    @State private var isHovered = false

    var body: some View {
        ZStack {
            if animatesIdle {
                Circle()
                    .fill(Theme.brandYellow.opacity(0.06))
                    .frame(width: size.side * 1.28, height: size.side * 1.28)
                    .blur(radius: 12)
                    .opacity(isBreathing ? 0.72 : 0.46)
            }

            Image("BellPepperMark")
                .resizable()
                .interpolation(.high)
                .antialiased(true)
                .scaledToFit()
                .frame(width: size.side, height: size.side)
                .padding(showsBacking ? size.side * 0.08 : 0)
                .background {
                    if showsBacking {
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .fill(Theme.brandYellowSoft)
                            .overlay {
                                RoundedRectangle(cornerRadius: 15, style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.58), lineWidth: 0.6)
                            }
                    }
                }
                .shadow(color: showsBacking ? Theme.brandYellow.opacity(0.10) : .clear, radius: 8, y: 3)
        }
        .scaleEffect(animatesIdle && !reduceMotion ? (isBreathing ? 1.012 : 1) : 1)
        .scaleEffect(isHovered ? 1.018 : 1)
        .rotationEffect(.degrees(animatesIdle && !reduceMotion && isBreathing ? 0.35 : 0))
        .animation(.easeOut(duration: 0.18), value: isHovered)
        .onHover { hovering in
            isHovered = hovering
        }
        .onAppear {
            guard animatesIdle, !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 6.2).repeatForever(autoreverses: true)) {
                isBreathing = true
            }
        }
        .accessibilityHidden(true)
    }
}

/// Linked-node motif — only for meaningful route/selection state (≤3 places).
struct BellLinkNodeMotif: View {
    var body: some View {
        HStack(spacing: 3) {
            Circle()
                .fill(Theme.brandYellow)
                .frame(width: 5, height: 5)
            Capsule()
                .fill(Theme.ink.opacity(0.35))
                .frame(width: 8, height: 1.5)
            Circle()
                .fill(Theme.interactive)
                .frame(width: 5, height: 5)
        }
        .accessibilityHidden(true)
    }
}

/// Single blue connection status for an available/active model.
struct BellLinkStatusDot: View {
    var active: Bool = true

    var body: some View {
        Circle()
            .fill(active ? Theme.interactive : Color.secondary.opacity(0.35))
            .frame(width: 6, height: 6)
            .accessibilityHidden(true)
    }
}
