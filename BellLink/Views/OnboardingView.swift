import SwiftUI

/// Short path: Welcome → Connect (optional) → Accept & start.
struct OnboardingFlow: View {
    @ObservedObject var engine: AgentEngine
    var onFinished: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var page = 0
    @State private var showConnectSheet = false
    @State private var acceptedLegal = false
    @State private var legalPreview: LegalDocument?

    private let pageCount = 3

    var body: some View {
        VStack(spacing: 0) {
            OnboardingHeader(page: page + 1, pageCount: pageCount)

            ZStack {
                switch page {
                case 0:
                    WelcomeOnboardingPage()
                case 1:
                    ConnectOnboardingPage(
                        engine: engine,
                        onConnect: { showConnectSheet = true },
                        onSetUpLater: advance
                    )
                default:
                    LegalAcceptPage(
                        accepted: $acceptedLegal,
                        onOpenDocument: { legalPreview = $0 }
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(reduceMotion ? .easeOut(duration: 0.16) : .easeOut(duration: 0.22), value: page)
        }
        .background { OnboardingBackground() }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            OnboardingFooter(
                page: page,
                pageCount: pageCount,
                canAdvance: page != 2 || acceptedLegal,
                reduceTransparency: reduceTransparency,
                onBack: page == 0 ? nil : goBack,
                action: advance
            )
        }
        .sheet(isPresented: $showConnectSheet) {
            ConnectProviderSheet(
                engine: engine,
                allowsSkip: true,
                onConnected: {},
                onSkip: {}
            )
        }
        .sheet(item: $legalPreview) { doc in
            LegalDocumentSheet(document: doc)
        }
    }

    private func advance() {
        if page == 2 {
            guard acceptedLegal else { return }
            LegalAcceptance.acceptCurrent()
            engine.smartRoutingEnabled = true
            UserDefaults.standard.set(true, forKey: "hasCompletedOnboarding")
            CloudPrefs.set(true, forKey: "hasCompletedOnboarding")
            onFinished()
            return
        }
        withAnimation(reduceMotion ? .easeOut(duration: 0.16) : .easeOut(duration: 0.22)) {
            page = min(page + 1, pageCount - 1)
        }
    }

    private func goBack() {
        withAnimation(reduceMotion ? .easeOut(duration: 0.16) : .easeOut(duration: 0.22)) {
            page = max(page - 1, 0)
        }
    }
}

private struct OnboardingBackground: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ZStack {
            Theme.canvas
            if !reduceTransparency {
                LinearGradient(
                    colors: [Theme.brand.opacity(0.08), .clear],
                    startPoint: .topLeading,
                    endPoint: .center
                )
            }
        }
        .ignoresSafeArea()
    }
}

private struct OnboardingHeader: View {
    let page: Int
    let pageCount: Int

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(Theme.appDisplayName)
                .font(.headline.weight(.semibold))

            Spacer(minLength: 16)

            Text("Step \(page) of \(pageCount)")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
                .contentTransition(.numericText())
                .accessibilityLabel("Step \(page) of \(pageCount)")
        }
        .frame(maxWidth: 760)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 32)
        .padding(.top, 22)
        .padding(.bottom, 10)
    }
}

private struct OnboardingFooter: View {
    let page: Int
    let pageCount: Int
    let canAdvance: Bool
    let reduceTransparency: Bool
    let onBack: (() -> Void)?
    let action: () -> Void

    private var buttonTitle: String {
        page == pageCount - 1 ? "Start Using Bell Link" : "Continue"
    }

    var body: some View {
        HStack(spacing: 16) {
            if let onBack {
                Button("Back", action: onBack)
                    .buttonStyle(.borderless)
                    .controlSize(.large)
            }

            Spacer(minLength: 0)

            Button(buttonTitle, action: action)
                .buttonStyle(.borderedProminent)
                .tint(Theme.interactive)
                .controlSize(.large)
                .frame(width: 248)
                .keyboardShortcut(.defaultAction)
                .disabled(!canAdvance)
        }
        .frame(maxWidth: 760)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 32)
        .padding(.vertical, 16)
        .background {
            if reduceTransparency {
                Theme.canvas
            } else {
                BellGlassBarBackground(
                    tint: Theme.canvas,
                    separator: Theme.hairline,
                    tintOpacity: 0.34,
                    reduceTransparency: false
                )
            }
        }
        .overlay(alignment: .top) { Divider() }
    }
}

private struct OnboardingPageContainer<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                content
                    .frame(maxWidth: 680, alignment: .leading)
                    .padding(.horizontal, 32)
                    .padding(.vertical, 28)
                    .frame(
                        maxWidth: .infinity,
                        minHeight: max(geo.size.height - 8, 0),
                        alignment: .center
                    )
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }
}

// MARK: - Pages

private struct WelcomeOnboardingPage: View {
    var body: some View {
        OnboardingPageContainer {
            VStack(alignment: .leading, spacing: 20) {
                VStack(spacing: 12) {
                    BellLinkBrandMark(size: .large)
                    Text("WELCOME TO BELL LINK")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.interactive)
                        .tracking(0.8)
                    Text("Welcome to Bell Link")
                        .font(.system(size: 30, weight: .semibold))
                        .multilineTextAlignment(.center)
                    Text("The intelligent BYOK AI client for Mac.")
                        .font(.body.weight(.medium))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Text("Connect your own providers, route each request intelligently, and keep control of every decision.")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: 560)
                }
                .frame(maxWidth: .infinity)

                VStack(spacing: 10) {
                    OnboardingFeatureRow(
                        icon: "key.fill",
                        title: "Bring your own keys",
                        detail: "Credentials stay in Keychain on this Mac."
                    )
                    OnboardingFeatureRow(
                        icon: "arrow.triangle.branch",
                        title: "Smart Route",
                        detail: "Bell Link can choose the best connected model for each request."
                    )
                    OnboardingFeatureRow(
                        icon: "slider.horizontal.3",
                        title: "You stay in control",
                        detail: "Review, override, and understand every automatic choice."
                    )
                }
                .frame(maxWidth: 600)
                .frame(maxWidth: .infinity)
            }
        }
    }
}

private struct ConnectOnboardingPage: View {
    @ObservedObject var engine: AgentEngine
    let onConnect: () -> Void
    let onSetUpLater: () -> Void

    private var connectedProviderNames: String {
        let names = engine.connectableProviders
            .filter { engine.connectedProviderIDs.contains($0.id) }
            .map { ProviderBrand.friendlyName(for: $0) }
        return names.joined(separator: ", ")
    }

    var body: some View {
        OnboardingPageContainer {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Connect your first provider")
                        .font(.system(size: 30, weight: .semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Add an API key now, or continue and connect providers later in Settings.")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if engine.hasAnyConnectedProvider {
                    Label("Connected: \(connectedProviderNames.isEmpty ? "Provider ready" : connectedProviderNames)", systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Theme.ok)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.ok.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "key.fill")
                        .foregroundStyle(Theme.interactive)
                        .frame(width: 28, height: 28)
                        .background(Theme.interactive.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Stored in Keychain")
                            .font(.body.weight(.medium))
                        Text("Bell Link sends requests directly to the provider you choose.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .padding(16)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Theme.cardBorder, lineWidth: 0.8)
                }

                HStack(spacing: 12) {
                    Button(engine.hasAnyConnectedProvider ? "Connect another provider" : "Choose a provider", action: onConnect)
                        .buttonStyle(.borderedProminent)
                        .tint(Theme.interactive)
                        .controlSize(.large)

                    if !engine.hasAnyConnectedProvider {
                        Button("Set up later", action: onSetUpLater)
                            .buttonStyle(.borderless)
                            .controlSize(.large)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: 600)
        }
    }
}

private struct LegalAcceptPage: View {
    @Binding var accepted: Bool
    var onOpenDocument: (LegalDocument) -> Void

    var body: some View {
        OnboardingPageContainer {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Review and continue")
                        .font(.system(size: 30, weight: .semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Please review and accept the policies required to use Bell Link.")
                        .font(.body)
                        .foregroundStyle(.secondary)
                }

                VStack(spacing: 0) {
                    ForEach(LegalDocument.allCases) { document in
                        LegalPolicyRow(document: document) {
                            onOpenDocument(document)
                        }
                        if document != LegalDocument.allCases.last {
                            Divider().padding(.leading, 16)
                        }
                    }
                }
                .padding(.vertical, 4)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Theme.cardBorder, lineWidth: 0.8)
                }

                Toggle(isOn: $accepted) {
                    Text("I have read and accept the Privacy Policy, Terms of Use, and AI Disclaimer.")
                        .font(.body)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .toggleStyle(.checkbox)
                .tint(Theme.interactive)
                .padding(16)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Theme.cardBorder, lineWidth: 0.8)
                }
                .accessibilityHint("Required to start using Bell Link")
            }
            .frame(maxWidth: 600)
        }
    }
}

private struct LegalPolicyRow: View {
    let document: LegalDocument
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: "doc.text")
                    .foregroundStyle(Theme.interactive)
                    .frame(width: 22)
                    .accessibilityHidden(true)
                Text(document.title)
                    .font(.body)
                    .foregroundStyle(.primary)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.horizontal, 16)
            .background(isHovered ? Color.primary.opacity(0.05) : .clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityLabel(document.title)
        .accessibilityHint("Opens the policy")
    }
}

private struct OnboardingFeatureRow: View {
    let icon: String
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(Theme.interactive)
                .frame(width: 32, height: 32)
                .background(Theme.interactive.opacity(0.11), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.body.weight(.medium))
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Theme.cardBorder, lineWidth: 0.8)
        }
    }
}

#Preview("Onboarding · Light") {
    OnboardingFlow(engine: AgentEngine()) {}
}

#Preview("Onboarding · Dark") {
    OnboardingFlow(engine: AgentEngine()) {}
        .preferredColorScheme(.dark)
}
