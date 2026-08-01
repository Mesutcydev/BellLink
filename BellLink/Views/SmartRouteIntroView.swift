import SwiftUI

/// Short Smart Route promo (~2.5s) with Skip always available.
struct SmartRouteIntroView: View {
    @ObservedObject var engine: AgentEngine
    var onFinished: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var beat: Beat = .idle
    @State private var routeProgress: CGFloat = 0
    @State private var selectedIndex = 1
    @State private var showActions = false

    private let ink = Color(red: 0.06, green: 0.07, blue: 0.09)
    private let candidates = [
        ProviderID.openai, ProviderID.anthropic, ProviderID.gemini, ProviderID.qwenCode
    ]

    private enum Beat: Int, Comparable {
        case idle = 0
        case ask = 1
        case route = 2
        case chosen = 3

        static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    var body: some View {
        ZStack {
            ink.ignoresSafeArea()

            RadialGradient(
                colors: [Theme.brand.opacity(0.18), .clear],
                center: UnitPoint(x: 0.5, y: 0.28),
                startRadius: 8,
                endRadius: 320
            )
            .ignoresSafeArea()
            .allowsHitTesting(false)

            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    Button("Skip") { finish() }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.72))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)

                Spacer(minLength: 20)

                VStack(spacing: 28) {
                    BellLinkBrandMark(size: .hero)
                        .opacity(beat == .idle ? 1 : 0.9)
                        .scaleEffect(beat == .idle ? 1 : 0.92)
                        .animation(.spring(response: 0.45, dampingFraction: 0.86), value: beat)

                    Text(headline)
                        .font(.system(size: 28, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .tracking(-0.35)
                        .padding(.horizontal, 28)
                        .animation(.easeOut(duration: 0.28), value: beat)
                        .accessibilityAddTraits(.isHeader)

                    if beat >= .route {
                        routeCard
                            .transition(.opacity.combined(with: .scale(scale: 0.98)))
                    }
                }

                Spacer(minLength: 20)

                if showActions {
                    Button(action: finish) {
                        Text("Continue")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(Color(red: 0.08, green: 0.08, blue: 0.1))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(Theme.brandYellow, in: Capsule(style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 28)
                    .padding(.bottom, 36)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                    .accessibilityHint("Continues into chat with Smart Route on")
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear(perform: start)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Smart Route introduction")
    }

    private var headline: String {
        switch beat {
        case .idle, .ask:
            return "You ask.\nBell Link picks the route."
        case .route:
            return "Matching model to the job…"
        case .chosen:
            return "Transparent. Overridable.\nAlways yours."
        }
    }

    private var routeCard: some View {
        VStack(spacing: 18) {
            Text("Plan a 5-day trip to Japan.")
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.78))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12)

            HStack(spacing: 16) {
                ForEach(Array(candidates.enumerated()), id: \.element) { index, id in
                    ProviderLogoView(
                        providerID: id,
                        size: .medium,
                        presentation: .routingNode,
                        state: beat >= .chosen && index == selectedIndex ? .selected : .normal,
                        accessibilityHidden: true
                    )
                    .scaleEffect(beat >= .chosen && index == selectedIndex ? 1.08 : (beat >= .chosen ? 0.92 : 1))
                    .opacity(beat >= .chosen && index != selectedIndex ? 0.45 : 1)
                }
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.10))
                    Capsule()
                        .fill(Theme.brandYellow)
                        .frame(width: max(10, geo.size.width * routeProgress))
                        .shadow(color: Theme.brandYellow.opacity(0.45), radius: 8, y: 0)
                }
            }
            .frame(height: 4)
            .padding(.horizontal, 36)

            if beat >= .chosen {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.triangle.branch")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.brandYellow)
                    Text("Smart Route")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background {
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.08))
                }
                .overlay {
                    Capsule(style: .continuous)
                        .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.7)
                }
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .padding(.vertical, 22)
        .padding(.horizontal, 18)
        .frame(maxWidth: 360)
        .background {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color.white.opacity(0.06))
                .overlay {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.8)
                }
        }
        .padding(.horizontal, 28)
    }

    private func start() {
        if reduceMotion {
            beat = .chosen
            routeProgress = 1
            showActions = true
            return
        }

        Task { @MainActor in
            withAnimation(.easeOut(duration: 0.28)) { beat = .ask }
            try? await Task.sleep(nanoseconds: 550_000_000)

            withAnimation(.spring(response: 0.48, dampingFraction: 0.88)) { beat = .route }
            withAnimation(.easeInOut(duration: 0.9)) { routeProgress = 1 }
            try? await Task.sleep(nanoseconds: 950_000_000)

            withAnimation(.spring(response: 0.5, dampingFraction: 0.86)) { beat = .chosen }
            try? await Task.sleep(nanoseconds: 450_000_000)
            withAnimation(.easeOut(duration: 0.25)) { showActions = true }
        }
    }

    private func finish() {
        engine.smartRoutingEnabled = true
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        onFinished()
    }
}

#Preview("Smart Route Intro") {
    SmartRouteIntroView(engine: AgentEngine(), onFinished: {})
}
