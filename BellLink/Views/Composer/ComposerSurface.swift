import SwiftUI

enum ComposerActivity: Equatable {
    case idle
    case focused
    case preparing
    case thinking
    case streaming
    case tool
    case recording

    var isLive: Bool {
        switch self {
        case .preparing, .thinking, .streaming, .tool, .recording:
            return true
        case .idle, .focused:
            return false
        }
    }

    var accessibilityLabel: String {
        switch self {
        case .idle: return "Ready"
        case .focused: return "Composer focused"
        case .preparing: return "Preparing"
        case .thinking: return "Thinking"
        case .streaming: return "Receiving response"
        case .tool: return "Processing with a tool"
        case .recording: return "Listening"
        }
    }

    var tint: Color {
        switch self {
        case .recording: return Theme.danger
        case .tool: return Color.orange
        case .idle, .focused, .preparing, .thinking, .streaming: return Theme.brand
        }
    }

    var secondaryTint: Color {
        switch self {
        case .recording: return Color.orange
        case .tool: return Theme.brandYellow
        case .idle, .focused, .preparing, .thinking, .streaming: return Theme.brandEnd
        }
    }
}

struct ComposerSurface<Content: View>: View {
    let cornerRadius: CGFloat
    let activity: ComposerActivity
    let reduceTransparency: Bool
    let colorScheme: ColorScheme
    /// Theme isolation color — used as a soft fill under material.
    let isolation: Color
    var isUnavailable: Bool = false
    var isFocused: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false
    @ViewBuilder var content: () -> Content

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    }

    var body: some View {
        content()
            .background { surfaceBackground }
            .overlay {
                shape
                    .strokeBorder(
                        baseBorderColor,
                        lineWidth: activity == .focused ? 1.0 : (activity.isLive ? 1.15 : 0.75)
                    )
                    .allowsHitTesting(false)
            }
            .overlay {
                AnimatedComposerBorder(
                    cornerRadius: cornerRadius,
                    state: borderState,
                    reduceMotion: reduceMotion,
                    reduceTransparency: reduceTransparency,
                    colorScheme: colorScheme
                )
            }
            .clipShape(shape)
            .compositingGroup()
            .shadow(
                color: Color.black.opacity(colorScheme == .dark ? 0.24 : 0.06),
                radius: colorScheme == .dark ? 20 : 16,
                x: 0,
                y: colorScheme == .dark ? 8 : 7
            )
            .shadow(
                color: Color.black.opacity(colorScheme == .dark ? 0.12 : 0.035),
                radius: 2,
                x: 0,
                y: 1
            )
            .opacity(isUnavailable ? 0.92 : 1)
            .animation(.spring(response: 0.34, dampingFraction: 0.88), value: cornerRadius)
            .animation(.easeOut(duration: 0.18), value: isFocused)
            .animation(.easeInOut(duration: 0.22), value: activity)
            .onHover { hovering in
                withAnimation(.easeOut(duration: 0.18)) {
                    isHovered = hovering
                }
            }
            .accessibilityValue(activity.accessibilityLabel)
    }

    private var borderState: AnimatedComposerBorder.State {
        if isUnavailable { return .disabled }
        if activity == .recording { return .focused }
        if activity.isLive { return .streaming }
        if isFocused || activity == .focused { return .focused }
        if isHovered { return .hovered }
        return .idle
    }

    private var baseBorderColor: Color {
        if activity == .recording {
            return Theme.danger.opacity(colorScheme == .dark ? 0.46 : 0.34)
        }
        if activity.isLive {
            return Theme.brandYellowStrong.opacity(colorScheme == .dark ? 0.48 : 0.34)
        }
        if activity == .focused {
            return Theme.brandYellowStrong.opacity(colorScheme == .dark ? 0.52 : 0.40)
        }
        return Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.08)
    }

    @ViewBuilder
    private var surfaceBackground: some View {
        ZStack {
            if reduceTransparency {
                shape.fill(
                    colorScheme == .dark
                        ? Color.black.opacity(0.92)
                        : Color.white.opacity(0.96)
                )
            } else {
                shape.fill(.ultraThinMaterial)
                shape.fill(
                    colorScheme == .dark
                        ? Color.black.opacity(0.10)
                        : Color.white.opacity(0.18)
                )
                // Soft theme isolation so artwork doesn't blow through.
                shape.fill(isolation.opacity(colorScheme == .dark ? 0.25 : 0.16))
            }
        }
    }
}

private struct AnimatedComposerBorder: View {
    enum State {
        case idle
        case hovered
        case focused
        case streaming
        case disabled
    }

    let cornerRadius: CGFloat
    let state: State
    let reduceMotion: Bool
    let reduceTransparency: Bool
    let colorScheme: ColorScheme

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    }

    private var orbitPeriod: Double {
        switch state {
        case .idle: return 18
        case .hovered: return 9
        case .focused: return 6.2
        case .streaming: return 2.9
        case .disabled: return 1
        }
    }

    private var opacity: Double {
        switch state {
        case .idle: return 0.12
        case .hovered: return 0.25
        case .focused: return 0.38
        case .streaming: return 0.52
        case .disabled: return 0
        }
    }

    private var lineWidth: CGFloat {
        switch state {
        case .focused: return 1.25
        case .streaming: return 1.3
        default: return 1
        }
    }

    var body: some View {
        if state == .disabled {
            shape
                .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.07), lineWidth: 0.8)
                .allowsHitTesting(false)
        } else if reduceMotion || reduceTransparency {
            shape
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            Theme.brandYellowStrong.opacity(opacity),
                            Theme.brandYellow.opacity(opacity * 0.72),
                            Theme.softPeriwinkle.opacity(opacity * 0.24),
                            Theme.brandYellowStrong.opacity(opacity)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    ),
                    lineWidth: lineWidth
                )
                .allowsHitTesting(false)
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { context in
                let turns = context.date.timeIntervalSinceReferenceDate / orbitPeriod
                let phase = turns.truncatingRemainder(dividingBy: 1) * 360
                let colors = [
                    Color.clear,
                    Theme.brandYellowStrong.opacity(opacity),
                    Theme.brandYellowHighlight.opacity(opacity * 0.44),
                    Theme.softPeriwinkle.opacity(opacity * 0.28),
                    Color.clear
                ]
                ZStack {
                    shape
                        .stroke(
                            AngularGradient(
                                colors: colors,
                                center: .center,
                                angle: .degrees(phase)
                            ),
                            lineWidth: lineWidth
                        )
                    if state == .focused || state == .streaming {
                        shape
                            .stroke(
                                AngularGradient(
                                    colors: colors,
                                    center: .center,
                                    angle: .degrees(phase + 18)
                                ),
                                lineWidth: lineWidth
                            )
                            .blur(radius: state == .streaming ? 8 : 10)
                            .opacity(state == .streaming ? 0.12 : 0.08)
                    }
                }
                .allowsHitTesting(false)
            }
        }
    }
}
