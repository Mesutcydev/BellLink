import SwiftUI

enum ModelCapability: String, Hashable, CaseIterable, Identifiable {
    case tools, vision, reasoning, coding, fast, local, preview, onDevice

    var id: String { rawValue }

    var label: String {
        switch self {
        case .tools: return "Tools"
        case .vision: return "Vision"
        case .reasoning: return "Reasoning"
        case .coding: return "Coding"
        case .fast: return "Fast"
        case .local: return "Local"
        case .preview: return "Preview"
        case .onDevice: return "On-device"
        }
    }

    var systemImage: String? {
        switch self {
        case .tools: return "wrench.and.screwdriver"
        case .vision: return "eye"
        case .reasoning: return "brain.head.profile"
        case .coding: return "chevron.left.forwardslash.chevron.right"
        case .fast: return "bolt.fill"
        case .local, .onDevice: return "iphone"
        case .preview: return "flask"
        }
    }
}

/// Compact single-line capability badge — never wraps mid-word.
struct ModelCapabilityBadge: View {
    let capability: ModelCapability
    var emphasized: Bool = false

    var body: some View {
        HStack(spacing: 3) {
            if let systemImage = capability.systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 9, weight: .semibold))
            }
            Text(capability.label)
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .foregroundStyle(emphasized ? Theme.interactive : .secondary)
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(
            (emphasized ? Theme.interactive.opacity(0.12) : Theme.chip),
            in: RoundedRectangle(cornerRadius: BellUI.Radius.badge, style: .continuous)
        )
        .accessibilityHidden(true)
    }
}

struct ModelBadgeRow: View {
    let badges: [ModelCapability]
    var maxVisible: Int = 3

    var body: some View {
        HStack(spacing: 5) {
            ForEach(Array(badges.prefix(maxVisible))) { badge in
                ModelCapabilityBadge(
                    capability: badge,
                    emphasized: badge == .fast || badge == .reasoning || badge == .preview
                )
            }
        }
        .lineLimit(1)
    }
}
