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
                activityBorder
            }
            .clipShape(shape)
            .compositingGroup()
            .shadow(
                color: Color.black.opacity(colorScheme == .dark ? 0.38 : 0.12),
                radius: colorScheme == .dark ? 18 : 12,
                x: 0,
                y: colorScheme == .dark ? 8 : 4
            )
            .opacity(isUnavailable ? 0.92 : 1)
            .animation(.spring(response: 0.34, dampingFraction: 0.88), value: cornerRadius)
            .animation(.easeOut(duration: 0.18), value: isFocused)
            .animation(.easeInOut(duration: 0.22), value: activity)
            .accessibilityValue(activity.accessibilityLabel)
    }

    private var baseBorderColor: Color {
        if activity.isLive {
            return activity.tint.opacity(activity == .recording ? 0.45 : 0.28)
        }
        if activity == .focused {
            return activity.tint.opacity(colorScheme == .dark ? 0.34 : 0.24)
        }
        return Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.08)
    }

    @ViewBuilder
    private var activityBorder: some View {
        if activity.isLive && !reduceTransparency && !reduceMotion {
            if activity == .recording {
                shape
                    .strokeBorder(activity.tint.opacity(0.42), lineWidth: 1.35)
                    .shadow(color: activity.tint.opacity(0.28), radius: 5)
                    .allowsHitTesting(false)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { context in
                    let phase = context.date.timeIntervalSinceReferenceDate * 54
                    shape
                        .stroke(
                            AngularGradient(
                                colors: [
                                    activity.tint.opacity(0.02),
                                    activity.tint.opacity(0.08),
                                    activity.tint.opacity(0.92),
                                    activity.secondaryTint.opacity(0.66),
                                    activity.tint.opacity(0.08),
                                    activity.tint.opacity(0.02)
                                ],
                                center: .center,
                                angle: .degrees(phase)
                            ),
                            lineWidth: 1.8
                        )
                        .shadow(color: activity.tint.opacity(0.25), radius: 5)
                        .allowsHitTesting(false)
                }
            }
        } else if activity.isLive {
            shape
                .strokeBorder(activity.tint.opacity(0.42), lineWidth: 1.25)
                .allowsHitTesting(false)
        }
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
                shape.fill(.regularMaterial)
                shape.fill(
                    colorScheme == .dark
                        ? Color.black.opacity(0.18)
                        : Color.white.opacity(0.28)
                )
                // Soft theme isolation so artwork doesn't blow through.
                shape.fill(isolation.opacity(colorScheme == .dark ? 0.35 : 0.22))
            }
        }
    }
}
