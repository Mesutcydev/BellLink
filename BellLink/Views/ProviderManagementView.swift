import SwiftUI

/// Dedicated provider / API-key management screen — native Form/List.
struct ProviderManagementView: View {
    @ObservedObject var engine: AgentEngine
    @State private var keyDrafts: [String: String] = [:]
    @State private var expandedKeyID: String? = nil
    @State private var keyError: String? = nil

    var body: some View {
        List {
            Section {
                ForEach(keyProviders, id: \.id) { provider in
                    providerRow(provider)
                }
            } footer: {
                Text("Keys stay in this Mac’s local Keychain. Older builds’ keys must be saved once here; Bell Link no longer probes iCloud Keychain at launch. Drafts are never prefilled from storage.")
            }

            Section {
                Text("Custom endpoints receive your API key and prompts directly. Only use hosts you trust.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                TextField("Base URL", text: $engine.customBaseURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(.subheadline, design: .monospaced))
                    .accessibilityLabel("Custom base URL")

                TextField("Default model", text: $engine.customModel)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(.subheadline, design: .monospaced))
                    .accessibilityLabel("Custom default model")

                providerRow(
                    OpenAICompatibleProvider.custom(
                        baseURL: URL(string: engine.customBaseURL) ?? URL(string: "https://api.openai.com/v1")!,
                        model: engine.customModel
                    )
                )
            } header: {
                Text("Custom OpenAI-Compatible")
            } footer: {
                Text("Currently \(engine.customBaseURL.isEmpty ? "not set" : engine.customBaseURL)")
            }

            #if APPLE_FM
            Section {
                LabeledContent("On-Device") {
                    Text(AppleModels.onDeviceStatus)
                        .font(.caption)
                        .foregroundStyle(AppleModels.onDeviceAvailable ? Theme.ok : .secondary)
                }
                LabeledContent("Private Cloud") {
                    Text(AppleModels.privateCloudStatus)
                        .font(.caption)
                        .foregroundStyle(AppleModels.privateCloudAvailable ? Theme.ok : .secondary)
                }
            } header: {
                Text("Apple Intelligence")
            } footer: {
                Text("On-device and Private Cloud Compute need iOS 27+, Apple Intelligence, and a PCC-capable build.")
            }
            #endif
        }
        .listStyle(.insetGrouped)
        .bellListScreen(title: "Providers & API Keys")
        .alert("Couldn’t save key", isPresented: Binding(
            get: { keyError != nil },
            set: { if !$0 { keyError = nil } }
        )) {
            Button("OK", role: .cancel) { keyError = nil }
        } message: {
            Text(keyError ?? "")
        }
    }

    private var keyProviders: [any LLMProvider] {
        engine.connectableProviders
    }

    @ViewBuilder
    private func providerRow(_ provider: any LLMProvider) -> some View {
        let connected = engine.isProviderReady(provider.id)
        let expanded = expandedKeyID == provider.id

        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation {
                    expandedKeyID = expanded ? nil : provider.id
                }
            } label: {
                HStack(spacing: 12) {
                    ProviderLogoView(
                        providerID: provider.id,
                        size: .medium,
                        presentation: .contained,
                        accessibilityHidden: true
                    )
                    .frame(width: 40, height: 40)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(ProviderBrand.friendlyName(for: provider))
                            .font(.body)
                            .foregroundStyle(.primary)
                        Text(ProviderPrivacy.shortHost(for: provider.id))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 0)

                    if connected {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(Theme.ok)
                            .accessibilityLabel("Connected")
                    }

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(expanded ? 90 : 0))
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(ProviderBrand.definition(for: provider.id).accessibilityLabel), \(connected ? "connected" : "API key required")")
            }
            .buttonStyle(.plain)

            if expanded {
                VStack(alignment: .leading, spacing: 10) {
                    SecureField("Paste API key", text: Binding(
                        get: { keyDrafts[provider.id] ?? "" },
                        set: { keyDrafts[provider.id] = $0 }
                    ))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(.subheadline, design: .monospaced))
                    .onSubmit { commitKey(provider.id) }

                    HStack {
                        Button("Save") { commitKey(provider.id) }
                            .buttonStyle(.borderedProminent)
                            .disabled((keyDrafts[provider.id] ?? "")
                                .trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                        if connected {
                            Button("Clear", role: .destructive) {
                                _ = engine.setProviderAPIKey(nil, for: provider.id)
                                keyDrafts[provider.id] = ""
                                withAnimation { expandedKeyID = nil }
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                    .font(.subheadline.weight(.semibold))
                }
                .padding(.top, 10)
            }
        }
        .padding(.vertical, 2)
    }

    private func commitKey(_ providerID: String) {
        let value = keyDrafts[providerID]
        let ok = engine.setProviderAPIKey(value, for: providerID)
        if !ok {
            keyError = "Keychain refused the write. Check device passcode / iCloud Keychain and try again."
            return
        }
        keyDrafts[providerID] = ""
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation { expandedKeyID = nil }
        Task { await engine.refreshModels(for: providerID) }
    }
}
