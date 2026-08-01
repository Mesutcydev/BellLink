import SwiftUI

enum BellSettingsSection: String, CaseIterable, Identifiable {
    case general
    case routing
    case providers
    case tools
    case personalization
    case usage
    case privacy
    case support

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: return "General"
        case .routing: return "Models & Routing"
        case .providers: return "Providers"
        case .tools: return "Tools"
        case .personalization: return "Personalization"
        case .usage: return "Usage"
        case .privacy: return "Privacy"
        case .support: return "Support"
        }
    }

    var systemImage: String {
        switch self {
        case .general: return "gearshape"
        case .routing: return "arrow.triangle.branch"
        case .providers: return "key.fill"
        case .tools: return "wrench.and.screwdriver"
        case .personalization: return "text.quote"
        case .usage: return "chart.bar"
        case .privacy: return "lock.shield"
        case .support: return "questionmark.circle"
        }
    }
}

struct SettingsView: View {
    @ObservedObject var engine: AgentEngine
    @ObservedObject private var store = ConversationStore.shared
    @ObservedObject private var appLock = AppLock.shared
    @ObservedObject private var themeManager = ThemeManager.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var selection: BellSettingsSection? = .general
    @State private var legalSheet: LegalDocument?
    @State private var showModelPicker = false

    var body: some View {
        NavigationSplitView {
            SettingsSidebar(selection: $selection)
        } detail: {
            NavigationStack {
                SettingsDetailView(
                    section: selection ?? .general,
                    engine: engine,
                    store: store,
                    appLock: appLock,
                    themeManager: themeManager,
                    onOpenDocument: { legalSheet = $0 },
                    onShowModelPicker: { showModelPicker = true }
                )
            }
        }
        .navigationSplitViewStyle(.balanced)
        .frame(minWidth: 760, idealWidth: 800, minHeight: 540, idealHeight: 600)
        .background(Theme.warmCanvas)
        .tint(Theme.brandYellowStrong)
        #if os(macOS)
        .overlay {
            BellWindowChromeConfigurator()
                .frame(width: 1, height: 1)
                .allowsHitTesting(false)
        }
        #endif
        .preferredColorScheme(themeManager.appearanceMode.colorScheme)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HStack {
                Spacer(minLength: 0)
                Button("Done") {
                    CloudPrefs.pushFromUserDefaults()
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.primaryActionFill)
                .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .background {
                BellGlassBarBackground(
                    tint: Theme.secondaryWarmCanvas,
                    separator: Theme.hairline,
                    tintOpacity: 0.14,
                    reduceTransparency: reduceTransparency,
                    separatorEdge: .top
                )
            }
        }
        .task { await engine.refreshModels() }
        .sheet(item: $legalSheet) { document in
            LegalDocumentSheet(document: document)
                .frame(minWidth: 560, idealWidth: 720, minHeight: 520, idealHeight: 680)
        }
        .sheet(isPresented: $showModelPicker) {
            ChatModelPickerSheet(engine: engine)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                #if os(macOS)
                // Keep the model catalog visible on macOS; detents are ignored by
                // the native sheet host and otherwise produce a near-zero-height
                // sheet with clipped List content.
                .frame(minWidth: 620, idealWidth: 720, minHeight: 640, idealHeight: 760)
                #endif
                .presentationBackground(.thinMaterial)
        }
    }
}

private struct SettingsSidebar: View {
    @Binding var selection: BellSettingsSection?

    var body: some View {
        ScrollView {
            VStack(spacing: 3) {
                ForEach(BellSettingsSection.allCases) { section in
                    let isSelected = selection == section
                    Button {
                        selection = section
                    } label: {
                        Label(section.title, systemImage: section.systemImage)
                            .font(.system(size: 13.5, weight: isSelected ? .semibold : .regular))
                            .foregroundStyle(isSelected ? Theme.primaryText : Theme.secondaryText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10)
                            .frame(height: 34)
                            .background {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(isSelected ? Theme.brandYellow.opacity(0.22) : .clear)
                                    .overlay {
                                        if isSelected {
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .strokeBorder(Theme.brandYellowStrong.opacity(0.18), lineWidth: 0.75)
                                        }
                                    }
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 8)
        }
        .frame(minWidth: 190, idealWidth: 220)
        .scrollIndicators(.hidden)
        .background(Theme.secondaryWarmCanvas)
        .tint(Theme.brandYellowStrong)
    }
}

private struct SettingsDetailView: View {
    let section: BellSettingsSection
    @ObservedObject var engine: AgentEngine
    @ObservedObject var store: ConversationStore
    @ObservedObject var appLock: AppLock
    @ObservedObject var themeManager: ThemeManager
    let onOpenDocument: (LegalDocument) -> Void
    let onShowModelPicker: () -> Void

    @ViewBuilder
    var body: some View {
        switch section {
        case .general:
            GeneralSettingsDetail(themeManager: themeManager)
        case .routing:
            RoutingSettingsDetail(engine: engine, onShowModelPicker: onShowModelPicker)
        case .providers:
            ProviderManagementView(engine: engine)
        case .tools:
            ToolsSettingsView(engine: engine)
        case .personalization:
            PersonalizationSettingsDetail(engine: engine)
        case .usage:
            UsageCostsView(engine: engine)
        case .privacy:
            PrivacySettingsDetail(store: store, engine: engine, appLock: appLock)
        case .support:
            SupportSettingsDetail(onOpenDocument: onOpenDocument)
        }
    }
}

private struct GeneralSettingsDetail: View {
    @ObservedObject var themeManager: ThemeManager

    var body: some View {
        Form {
            Section {
                Picker("Appearance", selection: $themeManager.appearanceMode) {
                    ForEach(ThemeMode.allCases) { mode in
                        Text(mode.label).tag(mode)
                    }
                }

                LabeledContent("Theme", value: themeManager.appliedTheme.name)

                NavigationLink {
                    AppearanceSettingsView()
                } label: {
                    SettingsNavigationRow(
                        title: "Customize appearance",
                        subtitle: "Theme Studio, chat background, and semantic colors.",
                        systemImage: "paintbrush"
                    )
                }
            } header: {
                Text("Appearance")
            } footer: {
                Text("System follows the Mac appearance. Custom colors provide separate light and dark palettes.")
            }

            Section {
                SettingsCallout(
                    text: "Bell Link keeps provider credentials in Keychain, routes requests directly to the selected provider, and does not require a Bell Link account."
                )
            } header: {
                Text("App behavior")
            }
        }
        .settingsFormSurface(title: "General")
    }
}

private struct RoutingSettingsDetail: View {
    @ObservedObject var engine: AgentEngine
    let onShowModelPicker: () -> Void

    private var modelSummary: String {
        engine.smartRoutingEnabled ? "Smart Route" : ModelDisplayName.shortFriendly(engine.selectedModel)
    }

    private var readinessSummary: String {
        SmartRouteReadiness.resolve(engine: engine).label
    }

    var body: some View {
        Form {
            Section {
                Button(action: onShowModelPicker) {
                    SettingsNavigationRow(
                        title: "Model",
                        subtitle: "Choose the default model when Smart Route is off.",
                        value: modelSummary,
                        systemImage: "cpu"
                    )
                }
                .buttonStyle(.plain)

                Toggle(isOn: $engine.smartRoutingEnabled) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Smart Route")
                .font(.system(size: 14))
                        Text("Choose a connected model for each request while keeping the reason visible.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                LabeledContent("Status") {
                    Text(readinessSummary)
                        .foregroundStyle(SmartRouteReadiness.resolve(engine: engine).isReady ? Theme.ok : .secondary)
                }
            } header: {
                Text("Models & Routing")
            }

            if engine.smartRoutingEnabled {
                Section {
                    RoutingProfilePicker(
                        selection: Binding(
                            get: { engine.routingStrategy },
                            set: { engine.routingStrategy = $0 }
                        )
                    )
                } header: {
                    Text("Routing Profile")
                } footer: {
                    Text("Profiles guide Smart Route. Every automatic choice stays explainable and overridable.")
                }

                Section {
                    NavigationLink {
                        AllowedProvidersView(engine: engine)
                    } label: {
                        SettingsNavigationRow(
                            title: "Allowed Providers",
                            subtitle: engine.hasAnyConnectedProvider
                                ? "Choose which connected providers Smart Route may use."
                                : "No providers connected",
                            systemImage: "checklist"
                        )
                    }

                    NavigationLink {
                        LearnedPreferencesView()
                    } label: {
                        SettingsNavigationRow(
                            title: "Learned Preferences",
                            subtitle: "Review and reverse local routing preferences.",
                            systemImage: "brain.head.profile"
                        )
                    }
                }
            }
        }
        .settingsFormSurface(title: "Models & Routing")
    }
}

private struct PersonalizationSettingsDetail: View {
    @ObservedObject var engine: AgentEngine

    var body: some View {
        Form {
            Section {
                NavigationLink {
                    InstructionsEditorView(engine: engine)
                } label: {
                    SettingsNavigationRow(
                        title: "Instructions",
                        subtitle: "Optional guidance for the selected model.",
                        value: ModelDisplayName.shortFriendly(engine.selectedModel),
                        systemImage: "text.quote"
                    )
                }
            } header: {
                Text("Personalization")
            } footer: {
                Text("Instructions are stored on this Mac and applied to the selected provider and model. Response style controls are not shown because Bell Link does not expose a separate style setting.")
            }
        }
        .settingsFormSurface(title: "Personalization")
    }
}

private struct PrivacySettingsDetail: View {
    @ObservedObject var store: ConversationStore
    @ObservedObject var engine: AgentEngine
    @ObservedObject var appLock: AppLock

    var body: some View {
        Form {
            Section {
                Toggle(isOn: Binding(
                    get: { appLock.isEnabled },
                    set: { enabled in
                        appLock.isEnabled = enabled
                        if enabled { Task { await appLock.unlock() } }
                    }
                )) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(appLock.biometryLabel) Lock")
                        Text("Require device authentication when Bell Link is opened.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                if ConversationStore.supportsICloudChatSync {
                    Toggle(isOn: Binding(
                        get: { store.iCloudChatSyncEnabled },
                        set: { store.iCloudChatSyncEnabled = $0 }
                    )) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("iCloud Chat Sync")
                            Text(store.iCloudAvailable
                                 ? (store.iCloudChatSyncEnabled ? "Chats mirror to iCloud Drive" : "Available — sync is off")
                                 : "Unavailable on this Mac configuration")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .disabled(!store.iCloudAvailable)
                }
            } header: {
                Text("Privacy controls")
            } footer: {
                Text(ConversationStore.supportsICloudChatSync
                     ? (store.iCloudAvailable
                        ? "Chat sync is off by default. API keys always use Keychain independently."
                        : "Chat Drive sync is unavailable on this Mac configuration. API keys still use Keychain independently.")
                     : "Saved chats stay on this Mac. API keys stay in Keychain.")
            }

            Section {
                NavigationLink {
                    TrustCenterView(engine: engine)
                } label: {
                    SettingsNavigationRow(
                        title: "Privacy & Routing",
                        subtitle: "See where requests go and why Bell Link is direct-to-provider.",
                        systemImage: "lock.shield"
                    )
                }

                NavigationLink {
                    DataPrivacyView(store: store, engine: engine)
                } label: {
                    SettingsNavigationRow(
                        title: "Data handling details",
                        subtitle: "Keychain, chat storage, attachments, and custom endpoints.",
                        systemImage: "doc.text.magnifyingglass"
                    )
                }
            } header: {
                Text("Trust")
            }
        }
        .settingsFormSurface(title: "Privacy")
    }
}

private struct SupportSettingsDetail: View {
    let onOpenDocument: (LegalDocument) -> Void

    var body: some View {
        Form {
            Section {
                Button("Privacy Policy") { onOpenDocument(.privacy) }
                Button("Terms of Use") { onOpenDocument(.terms) }
                Button("AI Disclaimer") { onOpenDocument(.aiDisclaimer) }
            } header: {
                Text("Legal")
            }

            Section {
                Link(destination: URL(string: "https://mesut.uk/apps/belllink/support")!) {
                    SettingsNavigationRow(
                        title: "Help & Support",
                        subtitle: "Open Bell Link support in your browser.",
                        systemImage: "questionmark.circle"
                    )
                }

                NavigationLink {
                    AboutBellLinkView()
                } label: {
                    SettingsNavigationRow(
                        title: "About Bell Link",
                        subtitle: "Version and product links.",
                        systemImage: "info.circle"
                    )
                }
            } header: {
                Text("Support")
            }
        }
        .settingsFormSurface(title: "Support")
    }
}

private struct SettingsNavigationRow: View {
    let title: String
    let subtitle: String?
    let value: String?
    let systemImage: String

    init(title: String, subtitle: String? = nil, value: String? = nil, systemImage: String) {
        self.title = title
        self.subtitle = subtitle
        self.value = value
        self.systemImage = systemImage
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: systemImage)
                .foregroundStyle(Theme.interactive)
                .frame(width: 24)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.body)
                    .foregroundStyle(.primary)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 12)

            if let value {
                Text(value)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

        }
        .frame(minHeight: 42, alignment: .center)
        .contentShape(Rectangle())
    }
}

private struct SettingsCallout: View {
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "lock.shield")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Theme.brandYellowStrong)
                .frame(width: 24, height: 24)
                .background(Theme.brandYellow.opacity(0.14), in: RoundedRectangle(cornerRadius: 7, style: .continuous))

            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .bellSurface(.callout, cornerRadius: 12, tint: Theme.brandYellowSoft.opacity(0.56))
    }
}

private extension View {
    func settingsFormSurface(title: String) -> some View {
        self
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background(Theme.canvas)
            .navigationTitle(title)
            .frame(maxWidth: 800, maxHeight: .infinity)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            #if os(macOS)
            .toolbarBackground(.ultraThinMaterial, for: .windowToolbar)
            #else
            .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
            #endif
    }
}

// MARK: - Allowed providers

struct AllowedProvidersView: View {
    @ObservedObject var engine: AgentEngine

    private var providers: [any LLMProvider] {
        engine.availableProviders.filter { $0.id != ProviderID.custom }
    }

    var body: some View {
        List {
            Section {
                ForEach(providers, id: \.id) { provider in
                    let ready = engine.isProviderReady(provider.id) || ProviderID.isApple(provider.id)
                    Toggle(isOn: Binding(
                        get: { engine.isProviderAllowed(provider.id) },
                        set: { engine.setProviderAllowed(provider.id, allowed: $0) }
                    )) {
                        HStack(spacing: 12) {
                            ProviderLogoView(
                                providerID: provider.id,
                                size: .small,
                                presentation: .contained,
                                accessibilityHidden: true
                            )
                            VStack(alignment: .leading, spacing: 2) {
                                Text(ProviderBrand.friendlyName(for: provider))
                                Text(ready ? "Connected" : "Not configured")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .disabled(!ready)
                }
            } footer: {
                Text("Only connected providers can be included in Smart Route. Turn off a provider to exclude it.")
            }
        }
        .bellListScreen(title: "Allowed Providers")
    }
}

// MARK: - Usage & costs

struct UsageCostsView: View {
    @ObservedObject var engine: AgentEngine
    @State private var confirmReset = false

    private var usageProviderIDs: [String] {
        ProviderID.allKnown.filter { !ProviderID.isApple($0) }
    }

    private var providersWithUsage: [String] {
        usageProviderIDs.filter {
            engine.promptTokens(for: $0) > 0 || engine.completionTokens(for: $0) > 0
        }
    }

    private var estimatedTotal: Double {
        providersWithUsage.reduce(0) { $0 + engine.estimatedCost(for: $1) }
    }

    var body: some View {
        Form {
            Section {
                if engine.sessionCostUSD <= 0 && providersWithUsage.isEmpty {
                    ContentUnavailableView(
                        "No usage recorded yet",
                        systemImage: "chart.bar",
                        description: Text("After you send messages, Bell Link shows estimated spend from provider usage metadata.")
                    )
                    .listRowBackground(Color.clear)
                } else {
                    LabeledContent("This chat (session)") {
                        Text(costLabel(engine.sessionCostUSD))
                            .font(.body.monospacedDigit())
                    }
                    LabeledContent("Estimated total (tracked)") {
                        Text(costLabel(estimatedTotal))
                            .font(.body.monospacedDigit())
                    }
                }

                Stepper(value: Binding(
                    get: { engine.spendCapUSD },
                    set: { engine.spendCapUSD = $0 }
                ), in: 0...200, step: 1) {
                    LabeledContent("Session cap") {
                        Text(engine.spendCapUSD == 0
                             ? "Off"
                             : engine.spendCapUSD.formatted(.currency(code: "USD").precision(.fractionLength(0))))
                            .monospacedDigit()
                    }
                }
            } footer: {
                Text("All dollar amounts are estimates from published rates and reported tokens.")
            }

            Section("By Provider") {
                if providersWithUsage.isEmpty {
                    Text("No usage recorded yet.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(providersWithUsage, id: \.self) { providerID in
                        let prompt = engine.promptTokens(for: providerID)
                        let completion = engine.completionTokens(for: providerID)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(displayName(for: providerID))
                            Text(ProviderPrivacy.shortHost(for: providerID))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            HStack {
                                Text("In \(prompt.formatted())")
                                Spacer()
                                Text("Out \(completion.formatted())")
                            }
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            Text("Est. \(costLabel(engine.estimatedCost(for: providerID)))")
                                .font(.subheadline.monospacedDigit())
                        }
                        .padding(.vertical, 2)
                        .accessibilityElement(children: .combine)
                    }
                }
            }

            Section {
                Button("Reset Usage Stats", role: .destructive) {
                    confirmReset = true
                }
                .disabled(providersWithUsage.isEmpty && engine.sessionCostUSD <= 0)
            }
        }
        .settingsFormSurface(title: "Usage")
        .confirmationDialog("Reset usage statistics?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Reset", role: .destructive) { engine.resetTokenStats() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This clears token counts and estimated costs.")
        }
    }

    private func costLabel(_ value: Double) -> String {
        value.formatted(.currency(code: "USD").precision(.fractionLength(2...4)))
    }

    private func displayName(for providerID: String) -> String {
        engine.availableProviders.first { $0.id == providerID }?.displayName
            ?? ProviderBrand.friendlyName(forID: providerID)
    }
}
