import SwiftUI

/// Explicit states keep a provider-loading problem visible instead of
/// accidentally presenting an empty list as if it were valid content.
enum ProviderCatalogLoadState: Equatable {
    case loading
    case loaded
    case empty
    case failed
}

/// Guided Connect — a stable macOS provider-selection surface backed by the
/// same AgentEngine instance used by onboarding, chat, and Settings.
struct ConnectProviderSheet: View {
    @ObservedObject var engine: AgentEngine
    var allowsSkip: Bool = true
    var onConnected: (() -> Void)? = nil
    var onSkip: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @State private var navigationPath: [String] = []
    @State private var loadState: ProviderCatalogLoadState = .loading
    @State private var searchText = ""

    private var providers: [any LLMProvider] {
        engine.connectableProviders
    }

    private var visibleProviders: [any LLMProvider] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return providers }
        return providers.filter { provider in
            let definition = ProviderBrand.definition(for: provider.id)
            return ProviderBrand.friendlyName(for: provider).localizedCaseInsensitiveContains(query)
                || definition.summary.localizedCaseInsensitiveContains(query)
                || ProviderPrivacy.shortHost(for: provider.id).localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            VStack(spacing: 0) {
                ProviderSelectionHeader(
                    searchText: $searchText,
                    showsSearch: providers.count >= 8
                )

                Divider()

                catalogContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                ProviderSelectionFooter(
                    allowsSkip: allowsSkip,
                    onDismiss: dismissSheet
                )
            }
            .navigationDestination(for: String.self) { providerID in
                ProviderCredentialSetupView(
                    engine: engine,
                    providerID: providerID,
                    onConnected: {
                        navigationPath.removeAll()
                        onConnected?()
                    }
                )
                .frame(minWidth: 560, idealWidth: 620)
            }
        }
        .frame(
            minWidth: 560,
            idealWidth: 640,
            maxWidth: 760,
            minHeight: 480,
            idealHeight: 660,
            maxHeight: 820
        )
        .task {
            loadProviderCatalog()
        }
        .interactiveDismissDisabled(!allowsSkip && !engine.hasAnyConnectedProvider)
    }

    @ViewBuilder
    private var catalogContent: some View {
        switch loadState {
        case .loading:
            ProviderCatalogStateView(
                title: "Loading providers",
                message: "Preparing the supported providers for this Mac.",
                systemImage: "arrow.triangle.2.circlepath",
                actionTitle: nil,
                action: nil
            )
        case .loaded:
            if visibleProviders.isEmpty {
                ProviderCatalogStateView(
                    title: "No matching providers",
                    message: "Try a different search, or clear the search field to see every supported provider.",
                    systemImage: "magnifyingglass",
                    actionTitle: "Clear Search",
                    action: { searchText = "" }
                )
            } else {
                List {
                    Section {
                        ForEach(visibleProviders, id: \.id) { provider in
                            NavigationLink(value: provider.id) {
                                ProviderRow(provider: provider, engine: engine)
                            }
                            .buttonStyle(.plain)
                        }
                    } header: {
                        Text("Available providers")
                    } footer: {
                        Text("Choose a provider to add an API key. You can connect more providers later in Settings.")
                    }
                }
                .listStyle(.inset)
            }
        case .empty:
            ProviderCatalogStateView(
                title: "Providers couldn’t be loaded",
                message: "Bell Link could not find any configured providers. Try again or continue without connecting one.",
                systemImage: "exclamationmark.triangle",
                actionTitle: "Try Again",
                action: loadProviderCatalog
            )
        case .failed:
            ProviderCatalogStateView(
                title: "Providers couldn’t be loaded",
                message: "Something prevented Bell Link from reading its provider catalog.",
                systemImage: "exclamationmark.triangle",
                actionTitle: "Try Again",
                action: loadProviderCatalog
            )
        }
    }

    @MainActor
    private func loadProviderCatalog() {
        loadState = .loading
        let available = engine.connectableProviders
        loadState = available.isEmpty ? .empty : .loaded
    }

    private func dismissSheet() {
        onSkip?()
        dismiss()
    }
}

private struct ProviderSelectionHeader: View {
    @Binding var searchText: String
    let showsSearch: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Connect a provider")
                .font(.title2.weight(.semibold))
                .accessibilityAddTraits(.isHeader)

            Text("Choose a provider and add your own API key. Keys are stored in Keychain on this Mac.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if showsSearch {
                TextField("Search providers", text: $searchText)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.large)
                    .accessibilityLabel("Search providers")
            }
        }
        .frame(maxWidth: 680, alignment: .leading)
        .padding(.horizontal, 28)
        .padding(.vertical, 22)
    }
}

private struct ProviderSelectionFooter: View {
    let allowsSkip: Bool
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            Label("Credentials stay in Keychain and requests go directly to your chosen provider.", systemImage: "lock.fill")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 12)

            Button(allowsSkip ? "Not now" : "Close", action: onDismiss)
                .buttonStyle(.borderless)
                .controlSize(.large)
        }
        .frame(maxWidth: 680, alignment: .leading)
        .padding(.horizontal, 28)
        .padding(.vertical, 14)
        .background(Theme.surface)
        .overlay(alignment: .top) { Divider() }
    }
}

private struct ProviderCatalogStateView: View {
    let title: String
    let message: String
    let systemImage: String
    let actionTitle: String?
    let action: (() -> Void)?

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 28, weight: .medium))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            Text(title)
                .font(.headline)
                .multilineTextAlignment(.center)

            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)

            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.bordered)
                    .controlSize(.large)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(32)
        .accessibilityElement(children: .combine)
    }
}

private struct ProviderRow: View {
    let provider: any LLMProvider
    @ObservedObject var engine: AgentEngine

    private var isConnected: Bool { engine.isProviderReady(provider.id) }

    var body: some View {
        HStack(spacing: 14) {
            ProviderLogoView(
                providerID: provider.id,
                size: .medium,
                presentation: .contained,
                state: .normal,
                accessibilityHidden: true
            )
            .frame(width: 40, height: 40)

            VStack(alignment: .leading, spacing: 3) {
                Text(ProviderBrand.friendlyName(for: provider))
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary)
                Text(ProviderBrand.description(for: provider.id))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                Text(ProviderPrivacy.shortHost(for: provider.id))
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }

            Spacer(minLength: 12)

            VStack(alignment: .trailing, spacing: 4) {
                if isConnected {
                    Label("Connected", systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.ok)
                        .labelStyle(.titleAndIcon)
                } else {
                    Text("Connect")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.interactive)
                }
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .frame(minHeight: 68, alignment: .center)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "\(ProviderBrand.definition(for: provider.id).accessibilityLabel), \(isConnected ? "connected" : "not connected")"
        )
        .accessibilityHint("Opens API key setup")
        .accessibilityIdentifier("providerrow-\(provider.id)")
    }
}

// MARK: - Provider credential detail

struct ProviderCredentialSetupView: View {
    @ObservedObject var engine: AgentEngine
    let providerID: String
    var onConnected: (() -> Void)? = nil

    @State private var keyDraft = ""
    @State private var isSaving = false
    @State private var statusMessage: String?
    @State private var statusIsError = false
    @State private var confirmClear = false

    private var provider: (any LLMProvider)? {
        engine.availableProviders.first { $0.id == providerID }
    }

    private var connected: Bool {
        engine.isProviderReady(providerID)
    }

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    ProviderLogoView(
                        providerID: providerID,
                        size: .large,
                        presentation: .contained,
                        accessibilityHidden: true
                    )

                    VStack(alignment: .leading, spacing: 4) {
                        Text(provider.map { ProviderBrand.friendlyName(for: $0) }
                             ?? ProviderBrand.friendlyName(forID: providerID))
                            .font(.title3.weight(.semibold))
                        Text(ProviderBrand.description(for: providerID))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                Text(ProviderPrivacy.keychainSummary)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section {
                SecureField("Paste API key", text: $keyDraft)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(.body, design: .monospaced))
                    .accessibilityLabel("API key")

                if let url = ProviderPrivacy.keyURL(for: providerID) {
                    Link("Where to find your key", destination: url)
                        .font(.footnote)
                }

                Button {
                    Task { await saveAndValidate() }
                } label: {
                    if isSaving {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Text(connected ? "Update and Verify" : "Save and Verify")
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(keyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSaving)

                if let statusMessage {
                    Label(statusMessage, systemImage: statusIsError ? "exclamationmark.triangle" : "checkmark.circle")
                        .font(.footnote)
                        .foregroundStyle(statusIsError ? Theme.danger : Theme.ok)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } header: {
                Text("API key")
            } footer: {
                Text("Verification asks the provider for its model list. Your key is sent only in that direct request and is never logged by Bell Link.")
            }

            if connected {
                Section {
                    Button("Delete API Key", role: .destructive) {
                        confirmClear = true
                    }
                } footer: {
                    Text("The key is removed from Keychain on this Mac.")
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(Theme.canvas)
        .navigationTitle(provider.map { ProviderBrand.friendlyName(for: $0) }
                         ?? ProviderBrand.friendlyName(forID: providerID))
        .confirmationDialog("Delete this API key?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Delete Key", role: .destructive) {
                _ = engine.setProviderAPIKey(nil, for: providerID)
                keyDraft = ""
                statusMessage = nil
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The key is removed from Keychain on this Mac.")
        }
    }

    @MainActor
    private func saveAndValidate() async {
        let value = keyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        isSaving = true
        statusMessage = nil
        defer { isSaving = false }

        guard engine.setProviderAPIKey(value, for: providerID) else {
            statusIsError = true
            statusMessage = "Keychain refused the write. Check device passcode / iCloud Keychain and try again."
            return
        }

        keyDraft = ""
        engine.activeProviderID = providerID
        engine.smartRoutingEnabled = true

        await engine.refreshModels(for: providerID)
        let models = engine.fetchedModels[providerID] ?? []
        statusIsError = false
        statusMessage = models.isEmpty
            ? "Key saved. You can start chatting."
            : "Connected. \(models.count) models available."
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        onConnected?()
    }
}

/// Privacy-facing destination strings for Explain / Connect.
enum ProviderPrivacy {
    /// Short host for list rows (no “Direct to” prefix).
    static func shortHost(for providerID: String) -> String {
        switch providerID {
        case "openai": return "api.openai.com"
        case "anthropic": return "api.anthropic.com"
        case "gemini": return "generativelanguage.googleapis.com"
        case "grok": return "api.x.ai"
        case "mistral": return "api.mistral.ai"
        case "deepseek": return "api.deepseek.com"
        case "openrouter": return "openrouter.ai"
        case "longcat": return "api.longcat.chat"
        case "groq": return "api.groq.com"
        case "opencode": return "opencode.ai"
        case "qwen-code": return "dashscope.aliyuncs.com"
        case "kimi-code": return "api.kimi.com"
        case "custom": return "Custom endpoint"
        default:
            if providerID.hasPrefix("apple") { return "On-device / Apple" }
            return "Provider"
        }
    }

    static func destinationHost(for providerID: String) -> String {
        switch providerID {
        case "custom": return "Direct to your custom endpoint"
        default:
            if providerID.hasPrefix("apple") { return "On-device / Apple Private Cloud" }
            let host = shortHost(for: providerID)
            if host == "Provider" { return "Direct to provider" }
            return "Direct to \(host)"
        }
    }

    static func keyURL(for providerID: String) -> URL? {
        switch providerID {
        case "openai": return URL(string: "https://platform.openai.com/api-keys")
        case "anthropic": return URL(string: "https://console.anthropic.com/settings/keys")
        case "gemini": return URL(string: "https://aistudio.google.com/app/apikey")
        case "grok": return URL(string: "https://console.x.ai/")
        case "mistral": return URL(string: "https://console.mistral.ai/api-keys/")
        case "deepseek": return URL(string: "https://platform.deepseek.com/api_keys")
        case "openrouter": return URL(string: "https://openrouter.ai/keys")
        case "groq": return URL(string: "https://console.groq.com/keys")
        default: return nil
        }
    }

    static var keychainSummary: String {
        "API keys stay in Keychain on this Mac. Bell Link does not operate a proxy or account server for your chats."
    }
}
