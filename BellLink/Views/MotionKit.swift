import SwiftUI

private struct MotionAnimation<V: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let animation: Animation
    let value: V
    func body(content: Content) -> some View {
        content.animation(reduceMotion ? nil : animation, value: value)
    }
}

extension View {
    func motion<V: Equatable>(_ animation: Animation = Theme.snappy, value: V) -> some View {
        modifier(MotionAnimation(animation: animation, value: value))
    }

    func appearOnScroll() -> some View {
        modifier(ScrollAppear())
    }
}

private struct ScrollAppear: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            content.scrollTransition { view, phase in
                view
                    .opacity(phase.isIdentity ? 1 : 0.35)
                    .scaleEffect(phase.isIdentity ? 1 : 0.97)
            }
        }
    }
}
