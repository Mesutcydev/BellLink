import SwiftUI

// MARK: - Environment

private struct WorkspaceProgressKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

extension EnvironmentValues {
    /// 0…1 presentation progress for the chat/sidebar workspace.
    var workspaceProgress: CGFloat {
        get { self[WorkspaceProgressKey.self] }
        set { self[WorkspaceProgressKey.self] = newValue }
    }

    /// Compatibility alias used by toolbar chrome.
    var historyDrawerProgress: CGFloat {
        get { workspaceProgress }
        set { workspaceProgress = newValue }
    }
}

// MARK: - Progress helpers

enum HistoryDrawerProgress {
    /// Maps `value` into 0…1 across `[start, end]`.
    static func normalized(_ value: CGFloat, from start: CGFloat, to end: CGFloat) -> CGFloat {
        guard end > start else { return value >= end ? 1 : 0 }
        return min(max((value - start) / (end - start), 0), 1)
    }

    /// Soft resistance past a limit (UIScrollView-style).
    static func rubberBand(_ distance: CGFloat, limit: CGFloat, constant: CGFloat = 0.55) -> CGFloat {
        guard distance > 0, limit > 0 else { return 0 }
        return (constant * distance * limit) / (limit + constant * distance)
    }

    /// Allows slight overshoot past 0…1 while resisting hard stops.
    static func rubberBanded(_ raw: CGFloat) -> CGFloat {
        if raw < 0 {
            return -rubberBand(-raw, limit: 0.18)
        }
        if raw > 1 {
            return 1 + rubberBand(raw - 1, limit: 0.12)
        }
        return raw
    }
}

// MARK: - Gesture direction

enum HistoryDrawerDragAxis {
    case undecided
    case horizontal
    case vertical
}

// MARK: - Toolbar sidebar toggle (lives on the chat panel)

struct HistoryToolbarButton: View {
    var isOpen: Bool
    var action: () -> Void

    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        Button(action: action) {
            Image(systemName: isOpen ? "sidebar.leading" : "line.3.horizontal")
                .font(.system(size: 14, weight: .medium))
                .frame(width: 32, height: 32)
                .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(BellToolbarIconButtonStyle())
        .background(
            isOpen ? theme.accent.opacity(0.12) : .clear,
            in: RoundedRectangle(cornerRadius: 9, style: .continuous)
        )
        .accessibilityLabel(isOpen ? "Close sidebar" : "Open chats")
        .accessibilityAddTraits(isOpen ? .isSelected : [])
    }
}
