//
//  BellLinkAgentsSplashView.swift
//  Bell Link
//
//  Native SwiftUI splash animation for the yellow bell pepper icon.
//  Target: iOS 17+
//
//  Asset catalog setup:
//  1. Add an Image Set named "BellPepperSplash".
//  2. Put the light icon under Any Appearance.
//  3. Put the dark icon under Dark Appearance.
//  4. Keep both PNG files opaque and square.
//

import SwiftUI

// MARK: - Drop-in splash gate

/// Wrap the app's real root view with this type.
///
/// Example:
///
///     @main
///     struct BellLinkAgentsApp: App {
///         var body: some Scene {
///             WindowGroup {
///                 BellLinkAgentsSplashGate {
///                     ContentView()
///                 }
///             }
///         }
///     }
///
struct BellLinkAgentsSplashGate<Content: View>: View {
    @State private var isShowingSplash = true

    private let content: () -> Content

    init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    var body: some View {
        ZStack {
            // Defer mounting the real root until splash finishes so launch work
            // (Keychain, chat chrome) cannot stall the first frames / freeze on black.
            if !isShowingSplash {
                content()
                    .transition(
                        .opacity.combined(with: .scale(scale: 0.985))
                    )
            }

            if isShowingSplash {
                BellLinkAgentsSplashView {
                    withAnimation(.easeOut(duration: 0.32)) {
                        isShowingSplash = false
                    }
                }
                .transition(
                    .asymmetric(
                        insertion: .opacity,
                        removal: .opacity.combined(with: .scale(scale: 1.025))
                    )
                )
                .zIndex(10)
            }
        }
        .animation(.easeOut(duration: 0.32), value: isShowingSplash)
    }
}

// MARK: - Splash screen

struct BellLinkAgentsSplashView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let onFinished: () -> Void

    // Opaque immediately — animating from 0 left a black frame if main-thread work delayed `.task`.
    @State private var backgroundOpacity = 1.0

    @State private var haloTrim: CGFloat = 0
    @State private var haloRotation = -45.0

    @State private var iconOpacity = 0.0
    @State private var iconScale: CGFloat = 0.56
    @State private var iconRotation = -10.0
    @State private var iconBlur: CGFloat = 12
    @State private var iconYOffset: CGFloat = 22

    @State private var shineX: CGFloat = -1.6
    @State private var sparkleOpacity = 0.0
    @State private var sparkleScale: CGFloat = 0.35

    @State private var bellOpacity = 0.0
    @State private var bellOffset: CGFloat = -18
    @State private var bellBlur: CGFloat = 7

    @State private var linkOpacity = 0.0
    @State private var linkOffset: CGFloat = 18
    @State private var linkBlur: CGFloat = 7

    @State private var colonOpacity = 0.0
    @State private var colonScale: CGFloat = 0.4

    @State private var agentsOpacity = 0.0
    @State private var agentsOffset: CGFloat = 18
    @State private var agentsBlur: CGFloat = 8

    @State private var connectorProgress: CGFloat = 0
    @State private var typingProgress: CGFloat = 0

    @State private var floating = false
    @State private var didFinish = false

    init(onFinished: @escaping () -> Void = {}) {
        self.onFinished = onFinished
    }

    var body: some View {
        ZStack {
            splashBackground
                .opacity(backgroundOpacity)
                .ignoresSafeArea()

            VStack(spacing: 24) {
                iconStage
                wordmarkStage
            }
            .offset(y: floating ? -3 : 0)
            .scaleEffect(floating ? 1.008 : 1)
            .padding(.horizontal, 22)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            finish()
        }
        .task {
            await runSequence()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Bell Link")
        .accessibilityHint("Intelligent BYOK AI client")
    }

    // MARK: Background

    private var splashBackground: some View {
        ZStack {
            backgroundColor

            RadialGradient(
                colors: [
                    Theme.brand.opacity(colorScheme == .dark ? 0.16 : 0.10),
                    Color.clear
                ],
                center: UnitPoint(x: 0.50, y: 0.42),
                startRadius: 12,
                endRadius: 390
            )

            LinearGradient(
                colors: [
                    Color.clear,
                    Color.black.opacity(colorScheme == .dark ? 0.18 : 0.02)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    private var backgroundColor: Color {
        colorScheme == .dark
            ? Color(red: 0.025, green: 0.026, blue: 0.030)
            : .white
    }

    // MARK: Icon

    private var iconStage: some View {
        ZStack {
            Circle()
                .fill(Theme.brand.opacity(colorScheme == .dark ? 0.20 : 0.12))
                .frame(width: 250, height: 250)
                .blur(radius: 28)
                .scaleEffect(iconScale)
                .opacity(iconOpacity)

            Circle()
                .trim(from: 0, to: haloTrim)
                .stroke(
                    Color.primary.opacity(colorScheme == .dark ? 0.34 : 0.24),
                    style: StrokeStyle(
                        lineWidth: 3,
                        lineCap: .round,
                        dash: [1, 12]
                    )
                )
                .frame(width: 238, height: 238)
                .rotationEffect(.degrees(haloRotation))

            Image("BellPepperSplash")
                .resizable()
                .interpolation(.high)
                .antialiased(true)
                .scaledToFit()
                .frame(width: 216, height: 216)
                // Dark outlined pepper only — never template-tinted or theme-switched.
                .overlay {
                    shineOverlay
                }
                .scaleEffect(iconScale)
                .rotationEffect(.degrees(iconRotation))
                .offset(y: iconYOffset)
                .blur(radius: iconBlur)
                .opacity(iconOpacity)
                .shadow(
                    color: Color.black.opacity(colorScheme == .dark ? 0.34 : 0.12),
                    radius: colorScheme == .dark ? 20 : 14,
                    x: 0,
                    y: 10
                )

            sparkle
                .offset(x: 78, y: -76)
                .opacity(sparkleOpacity)
                .scaleEffect(sparkleScale)
        }
        .frame(width: 270, height: 270)
    }

    private var shineOverlay: some View {
        LinearGradient(
            colors: [
                .clear,
                .white.opacity(0.02),
                .white.opacity(0.46),
                .white.opacity(0.06),
                .clear
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
        .frame(width: 64)
        .offset(x: shineX * 180)
        .rotationEffect(.degrees(10))
        .blendMode(.screen)
        .allowsHitTesting(false)
    }

    private var sparkle: some View {
        ZStack {
            Capsule()
                .frame(width: 4, height: 25)

            Capsule()
                .frame(width: 25, height: 4)
        }
        .foregroundStyle(Theme.brand)
        .rotationEffect(.degrees(12))
        .shadow(color: Theme.brand.opacity(0.45), radius: 7)
    }

    // MARK: Bell Link wordmark

    private var wordmarkStage: some View {
        VStack(spacing: 14) {
            ViewThatFits(in: .horizontal) {
                horizontalWordmark
                compactWordmark
            }

            Text(Theme.appTagline)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(agentsGradient)
                .multilineTextAlignment(.center)
                .opacity(agentsOpacity)
                .offset(y: agentsOffset * 0.35)
                .blur(radius: agentsBlur * 0.5)
                .padding(.horizontal, 12)

            typingIndicator
        }
    }

    private var horizontalWordmark: some View {
        HStack(spacing: 7) {
            Text("Bell")
                .opacity(bellOpacity)
                .offset(x: bellOffset)
                .blur(radius: bellBlur)

            Text("Link")
                .opacity(linkOpacity)
                .offset(x: linkOffset)
                .blur(radius: linkBlur)
        }
        .font(.system(size: 38, weight: .black, design: .rounded))
        .tracking(-1.15)
        .foregroundStyle(Color.primary)
        .lineLimit(1)
        .minimumScaleFactor(0.78)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var compactWordmark: some View {
        HStack(spacing: 7) {
            Text("Bell")
                .opacity(bellOpacity)
                .offset(x: bellOffset)
                .blur(radius: bellBlur)

            Text("Link")
                .opacity(linkOpacity)
                .offset(x: linkOffset)
                .blur(radius: linkBlur)
        }
        .font(.system(size: 38, weight: .black, design: .rounded))
        .tracking(-1.15)
        .foregroundStyle(Color.primary)
    }

    private var agentsGradient: LinearGradient {
        Theme.brandGradient
    }

    // MARK: Chat / agent indicator

    private var typingIndicator: some View {
        HStack(spacing: 7) {
            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .fill(index == 1 ? Theme.brandEnd : Theme.brand)
                    .frame(width: 6, height: 6)
                    .scaleEffect(dotScale(for: index))
                    .opacity(dotOpacity(for: index))
            }

            Capsule()
                .fill(Color.primary.opacity(0.18))
                .frame(width: 26, height: 3)
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(agentsGradient)
                        .frame(width: 26 * connectorProgress, height: 3)
                }
                .padding(.leading, 4)
        }
        .frame(height: 12)
        .accessibilityHidden(true)
    }

    private func dotScale(for index: Int) -> CGFloat {
        let start = CGFloat(index) * 0.22
        let local = max(0, min(1, (typingProgress - start) / 0.45))
        return 0.35 + (0.65 * local)
    }

    private func dotOpacity(for index: Int) -> Double {
        let start = CGFloat(index) * 0.22
        let local = max(0, min(1, (typingProgress - start) / 0.45))
        return Double(local)
    }

    // MARK: Animation sequence

    @MainActor
    private func runSequence() async {
        guard !didFinish else { return }

        if reduceMotion {
            applyFinalState()
            try? await Task.sleep(nanoseconds: 850_000_000)
            finish()
            return
        }

        withAnimation(.easeOut(duration: 0.22)) {
            backgroundOpacity = 1
        }

        try? await Task.sleep(nanoseconds: 80_000_000)

        withAnimation(.easeOut(duration: 0.46)) {
            haloTrim = 1
            haloRotation = 0
        }

        try? await Task.sleep(nanoseconds: 90_000_000)

        withAnimation(.spring(response: 0.56, dampingFraction: 0.67)) {
            iconOpacity = 1
            iconScale = 1
            iconRotation = 0
            iconBlur = 0
            iconYOffset = 0
        }

        try? await Task.sleep(nanoseconds: 260_000_000)

        withAnimation(.easeInOut(duration: 0.52)) {
            shineX = 1.6
        }

        withAnimation(.spring(response: 0.40, dampingFraction: 0.55)) {
            sparkleOpacity = 1
            sparkleScale = 1
        }

        try? await Task.sleep(nanoseconds: 100_000_000)

        withAnimation(.spring(response: 0.42, dampingFraction: 0.76)) {
            bellOpacity = 1
            bellOffset = 0
            bellBlur = 0
        }

        try? await Task.sleep(nanoseconds: 80_000_000)

        withAnimation(.spring(response: 0.42, dampingFraction: 0.76)) {
            linkOpacity = 1
            linkOffset = 0
            linkBlur = 0
        }

        try? await Task.sleep(nanoseconds: 90_000_000)

        withAnimation(.spring(response: 0.34, dampingFraction: 0.58)) {
            colonOpacity = 1
            colonScale = 1
        }

        try? await Task.sleep(nanoseconds: 70_000_000)

        withAnimation(.spring(response: 0.48, dampingFraction: 0.72)) {
            agentsOpacity = 1
            agentsOffset = 0
            agentsBlur = 0
        }

        try? await Task.sleep(nanoseconds: 80_000_000)

        withAnimation(.easeOut(duration: 0.52)) {
            typingProgress = 1
            connectorProgress = 1
        }

        try? await Task.sleep(nanoseconds: 210_000_000)

        withAnimation(
            .easeInOut(duration: 0.85)
                .repeatForever(autoreverses: true)
        ) {
            floating = true
        }

        try? await Task.sleep(nanoseconds: 700_000_000)
        finish()
    }

    @MainActor
    private func applyFinalState() {
        backgroundOpacity = 1
        haloTrim = 1
        haloRotation = 0

        iconOpacity = 1
        iconScale = 1
        iconRotation = 0
        iconBlur = 0
        iconYOffset = 0

        shineX = 1.6
        sparkleOpacity = 1
        sparkleScale = 1

        bellOpacity = 1
        bellOffset = 0
        bellBlur = 0

        linkOpacity = 1
        linkOffset = 0
        linkBlur = 0

        colonOpacity = 1
        colonScale = 1

        agentsOpacity = 1
        agentsOffset = 0
        agentsBlur = 0

        typingProgress = 1
        connectorProgress = 1
    }

    @MainActor
    private func finish() {
        guard !didFinish else { return }
        didFinish = true
        onFinished()
    }
}

// MARK: - Preview

#Preview("Light") {
    BellLinkAgentsSplashView()
        .preferredColorScheme(.light)
}

#Preview("Dark") {
    BellLinkAgentsSplashView()
        .preferredColorScheme(.dark)
}
