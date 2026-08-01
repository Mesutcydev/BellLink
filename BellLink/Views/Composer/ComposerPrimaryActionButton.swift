import SwiftUI

struct ComposerPrimaryActionButton: View {
    let isRunning: Bool
    let canSend: Bool
    let reduceMotion: Bool
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(fill)

                if isRunning {
                    RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                        .fill(stopGlyph)
                        .frame(width: 12, height: 12)
                        .transition(.opacity.combined(with: .scale(scale: 0.85)))
                } else {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(arrowColor)
                        .transition(.opacity.combined(with: .scale(scale: 0.85)))
                }
            }
            .frame(width: ComposerMetrics.primarySize, height: ComposerMetrics.primarySize)
            .overlay {
                Circle()
                    .strokeBorder(stroke, lineWidth: 0.7)
            }
            .contentShape(Circle())
            .animation(reduceMotion ? .easeOut(duration: 0.12) : .smooth(duration: 0.22), value: isRunning)
            .animation(reduceMotion ? .easeOut(duration: 0.12) : .smooth(duration: 0.22), value: canSend)
        }
        .buttonStyle(ComposerCircularButtonStyle())
        .disabled(!isRunning && !canSend)
        .accessibilityLabel(isRunning ? "Stop generating" : "Send message")
    }

    private var fill: Color {
        if isRunning {
            return colorScheme == .dark ? Color.white.opacity(0.075) : Color.black.opacity(0.06)
        }
        if canSend { return GlassChrome.pepperYellow }
        return colorScheme == .dark ? Color.white.opacity(0.075) : Color.black.opacity(0.06)
    }

    private var arrowColor: Color {
        if canSend { return GlassChrome.pepperOnYellow }
        return colorScheme == .dark ? Color.white.opacity(0.48) : Color.primary.opacity(0.35)
    }

    private var stopGlyph: Color {
        colorScheme == .dark ? Color.white.opacity(0.94) : Color.primary.opacity(0.85)
    }

    private var stroke: Color {
        if canSend && !isRunning {
            return Color.black.opacity(0.12)
        }
        return Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.08)
    }
}
