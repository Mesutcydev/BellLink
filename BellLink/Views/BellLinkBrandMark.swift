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

    var body: some View {
        Image("BellPepperMark")
            .resizable()
            .interpolation(.high)
            .antialiased(true)
            .scaledToFit()
            .frame(width: size.side, height: size.side)
            .padding(showsBacking ? size.side * 0.08 : 0)
            .background {
                if showsBacking {
                    RoundedRectangle(cornerRadius: size.side * 0.22, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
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
