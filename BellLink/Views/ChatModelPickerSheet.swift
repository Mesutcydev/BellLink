import SwiftUI

/// Production model selector — summary, top search, filters, collapsible providers.
struct ChatModelPickerSheet: View {
    @ObservedObject var engine: AgentEngine
    @ObservedObject private var memories = ModelMemoryStore.shared
    @ObservedObject private var recents = ModelRecentsStore.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var query = ""
    @State private var filter: ModelCapabilityFilter = .all
    @State private var expandedProviderIDs: Set<String> = []
    @State private var didSeedExpansion = false
    @State private var configureProviderID: String?
    @State private var pendingModelSelection: PendingModelSelection?
    @State private var detailsTarget: ModelDetailsTarget?

    /// Show a compact preview in-sheet; drill in for the rest.
    private let inlineModelLimit = 6

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ModelPickerSelectionSummary(engine: engine)
                        .listRowBackground(Color.clear)
                }

                Section {
                    SmartRoutingRow(
                        isOn: $engine.smartRoutingEnabled,
                        readinessLabel: smartRouteReadiness
                    )

                    if engine.smartRoutingEnabled {
                        Picker("Profile", selection: Binding(
                            get: { engine.routingStrategy },
                            set: { engine.routingStrategy = $0 }
                        )) {
                            ForEach(RoutingStrategy.allCases) { strategy in
                                Text(strategy.profileName).tag(strategy)
                            }
                        }
                        .pickerStyle(.menu)
                        Text(engine.routingStrategy.profileDetail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    BellSectionHeader(title: "Smart Route")
                }

                if !engine.smartRoutingEnabled, !recents.recent.isEmpty, query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Section {
                        ForEach(recents.recent) { item in
                            Button {
                                selectRecent(providerID: item.providerID, modelID: item.modelID)
                            } label: {
                                HStack(spacing: BellUI.Space.row) {
                                    ProviderLogo(providerID: item.providerID, size: .compact)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(ModelDisplayName.friendly(item.modelID))
                                            .foregroundStyle(.primary)
                                        Text(ProviderPrivacy.destinationHost(for: item.providerID))
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    Spacer(minLength: 0)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Recent \(ModelDisplayName.friendly(item.modelID))")
                        }
                    } header: {
                        BellSectionHeader(title: "Recent")
                    }
                }

                if engine.smartRoutingEnabled {
                    Section {
                        Label {
                            Text("Smart Route is active. Selecting a provider model below switches to manual mode.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } icon: {
                            Image(systemName: "sparkles")
                                .foregroundStyle(Theme.brand)
                        }
                        .listRowBackground(Theme.brand.opacity(0.08))
                    }
                }

                Section {
                    ModelPickerFilterBar(selection: $filter)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }

                if visibleProviderEntries.isEmpty {
                    Section {
                        emptyState
                    }
                } else {
                    ForEach(visibleProviderEntries, id: \.provider.id) { entry in
                        providerSection(entry)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Model")
            .navigationBarTitleDisplayMode(.inline)
            #if os(iOS)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search models or providers")
            #else
            .searchable(text: $query, placement: .toolbar, prompt: "Search models or providers")
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .task {
                seedExpansionIfNeeded()
            }
            .onChange(of: filter) { _, _ in
                expandProvidersMatchingFilter()
            }
            .onChange(of: query) { _, _ in
                if !normalizedQuery.isEmpty {
                    expandProvidersMatchingFilter()
                }
            }
            .sheet(item: Binding(
                get: { configureProviderID.map { ProviderConfigTarget(id: $0) } },
                set: { configureProviderID = $0?.id }
            )) { _ in
                NavigationStack {
                    ProviderManagementView(engine: engine)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Done") {
                                    applyPendingSelectionIfReady()
                                    configureProviderID = nil
                                }
                            }
                        }
                }
            }
            .onChange(of: configureProviderID) { _, newValue in
                if newValue == nil {
                    applyPendingSelectionIfReady()
                }
            }
            .sheet(item: $detailsTarget) { target in
                NavigationStack {
                    if let provider = engine.availableProviders.first(where: { $0.id == target.providerID }) {
                        ModelDetailsView(
                            provider: provider,
                            modelID: target.modelID,
                            isReady: engine.isProviderReady(provider.id) || provider.id == ProviderID.custom,
                            needsKey: AgentEngine.requiresAPIKey(provider.id) && !engine.isProviderReady(provider.id)
                        )
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Done") { detailsTarget = nil }
                            }
                        }
                    }
                }
                .presentationDetents([.medium, .large])
            }
        }
    }

    // MARK: - Empty / no results

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: BellUI.Space.compact) {
            Text(emptyTitle)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
            Text(emptySubtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if filter != .all || !normalizedQuery.isEmpty {
                Button("Clear filters") {
                    filter = .all
                    query = ""
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.interactive)
                .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, BellUI.Space.compact)
        .accessibilityElement(children: .combine)
    }

    private var emptyTitle: String {
        if !normalizedQuery.isEmpty { return "No matching models" }
        if filter == .connected { return "No connected providers" }
        return "No models in this filter"
    }

    private var emptySubtitle: String {
        if !normalizedQuery.isEmpty {
            return "Try another search, or clear filters to browse all providers."
        }
        if filter == .connected {
            return "Add an API key under a provider, then models appear here."
        }
        return "Switch filters to explore Fast, Reasoning, Coding, or Vision models."
    }

    // MARK: - Provider section

    @ViewBuilder
    private func providerSection(_ entry: ProviderModelEntry) -> some View {
        let provider = entry.provider
        let models = entry.models
        let needsKey = AgentEngine.requiresAPIKey(provider.id) && !engine.isProviderReady(provider.id)
        let status = connectionStatus(for: provider)
        let expanded = expandedProviderIDs.contains(provider.id)
        let searching = !normalizedQuery.isEmpty || filter != .all
        let visibleModels = (expanded && !searching) ? Array(models.prefix(inlineModelLimit)) : (expanded ? models : [])
        let hasMore = expanded && !searching && models.count > inlineModelLimit

        Section {
            if expanded {
                if models.isEmpty {
                    Text("No matching models")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(visibleModels, id: \.self) { model in
                        modelButton(provider: provider, model: model, needsKey: needsKey)
                    }
                    if hasMore {
                        NavigationLink {
                            ProviderModelsDetailView(
                                engine: engine,
                                providerID: provider.id,
                                models: models,
                                onSelect: { model in
                                    selectOrConfigure(
                                        provider: provider,
                                        model: model,
                                        needsKey: needsKey,
                                        ready: engine.isProviderReady(provider.id) || provider.id == ProviderID.custom,
                                        appleBlocked: !AgentEngine.requiresAPIKey(provider.id) && !appleModelUsable(provider.id)
                                    )
                                },
                                onDetails: { model in
                                    detailsTarget = ModelDetailsTarget(providerID: provider.id, modelID: model)
                                },
                                onAddKey: needsKey ? {
                                    pendingModelSelection = PendingModelSelection(providerID: provider.id, modelID: models[0])
                                    configureProviderID = provider.id
                                } : nil
                            )
                        } label: {
                            Text("See all \(models.count) models")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.interactive)
                        }
                    }
                }
            }
        } header: {
            ProviderSectionHeader(
                providerID: provider.id,
                title: sectionTitle(for: provider),
                subtitle: sectionSubtitle(for: provider, modelCount: models.count),
                status: status,
                isExpanded: expanded,
                onToggle: {
                    toggleExpanded(provider.id)
                },
                onAction: AgentEngine.requiresAPIKey(provider.id) || provider.id == ProviderID.custom
                    ? { configureProviderID = provider.id }
                    : nil
            )
            .textCase(nil)
        } footer: {
            if let note = sectionFooter(for: provider), expanded {
                Text(note)
            }
        }
    }

    @ViewBuilder
    private func modelButton(provider: any LLMProvider, model: String, needsKey: Bool) -> some View {
        let ready = engine.isProviderReady(provider.id) || provider.id == ProviderID.custom
        let selected = engine.activeProviderID == provider.id
            && engine.selectedModel == model
            && !needsKey
            && !engine.smartRoutingEnabled
        let appleBlocked = !AgentEngine.requiresAPIKey(provider.id) && !appleModelUsable(provider.id)
        let unavailable = appleBlocked || (!ready && !needsKey)
        let caps = provider.capabilities(for: model)
        let description: String = {
            if appleBlocked { return appleStatusDetail(for: provider.id) }
            if unavailable { return "Unavailable on this device" }
            return ModelCatalogPresentation.shortDescription(
                providerID: provider.id,
                modelID: model,
                caps: caps
            )
        }()
        let badges = unavailable
            ? []
            : ModelCatalogPresentation.badges(
                providerID: provider.id,
                modelID: model,
                caps: caps
            )

        Button {
            selectOrConfigure(
                provider: provider,
                model: model,
                needsKey: needsKey,
                ready: ready,
                appleBlocked: appleBlocked
            )
        } label: {
            CompactModelRow(
                title: ModelDisplayName.friendly(model),
                description: description,
                badges: badges,
                selected: selected,
                subdued: needsKey || unavailable,
                showsMemory: memories.hasMemory(providerID: provider.id, modelID: model)
            )
        }
        .buttonStyle(.plain)
        .listRowBackground(selected ? Color.accentColor.opacity(0.12) : nil)
        .accessibilityHint(needsKey ? "Opens provider setup" : (unavailable ? "" : "Selects this model"))
        .contextMenu {
            Button {
                detailsTarget = ModelDetailsTarget(providerID: provider.id, modelID: model)
            } label: {
                Label("Model details", systemImage: "info.circle")
            }
            if needsKey {
                Button {
                    pendingModelSelection = PendingModelSelection(providerID: provider.id, modelID: model)
                    configureProviderID = provider.id
                } label: {
                    Label("Add API key", systemImage: "key.fill")
                }
            }
        }
        .animation(reduceMotion ? .easeInOut(duration: 0.12) : .easeInOut(duration: 0.16), value: selected)
    }

    private var smartRouteReadiness: String {
        SmartRouteReadiness.resolve(engine: engine).label
    }

    private func selectOrConfigure(
        provider: any LLMProvider,
        model: String,
        needsKey: Bool,
        ready: Bool,
        appleBlocked: Bool
    ) {
        if needsKey {
            pendingModelSelection = PendingModelSelection(providerID: provider.id, modelID: model)
            configureProviderID = provider.id
            return
        }
        guard ready, !appleBlocked else { return }
        engine.smartRoutingEnabled = false
        engine.activeProviderID = provider.id
        engine.activeModelID = model
        recents.record(providerID: provider.id, modelID: model)
        if let lastUser = engine.transcript.last(where: { $0.role == .user })?.text {
            RoutingPreferenceStore.shared.recordOverride(prompt: lastUser, providerID: provider.id)
        }
        if let decision = engine.lastRoutingDecision {
            ReliabilityStore.shared.recordImmediateOverride()
            RoutingObservationStore.shared.recordOverride(task: decision.primaryTask, mode: decision.mode)
        }
        dismiss()
    }

    private func selectRecent(providerID: String, modelID: String) {
        guard let provider = engine.availableProviders.first(where: { $0.id == providerID }) else { return }
        let needsKey = AgentEngine.requiresAPIKey(provider.id) && !engine.isProviderReady(provider.id)
        let ready = engine.isProviderReady(provider.id) || provider.id == ProviderID.custom
        selectOrConfigure(provider: provider, model: modelID, needsKey: needsKey, ready: ready, appleBlocked: false)
    }

    private func applyPendingSelectionIfReady() {
        guard let pending = pendingModelSelection else { return }
        defer { pendingModelSelection = nil }
        guard engine.isProviderReady(pending.providerID) || pending.providerID == ProviderID.custom else {
            return
        }
        engine.smartRoutingEnabled = false
        engine.activeProviderID = pending.providerID
        engine.activeModelID = pending.modelID
        recents.record(providerID: pending.providerID, modelID: pending.modelID)
        dismiss()
    }

    // MARK: - Expansion

    private func toggleExpanded(_ providerID: String) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
            if expandedProviderIDs.contains(providerID) {
                expandedProviderIDs.remove(providerID)
            } else {
                expandedProviderIDs.insert(providerID)
            }
        }
    }

    private func seedExpansionIfNeeded() {
        guard !didSeedExpansion else { return }
        var seed = Set<String>()
        for provider in engine.availableProviders {
            let ready = engine.isProviderReady(provider.id) || provider.id == ProviderID.custom || ProviderID.isApple(provider.id)
            if ready || provider.id == engine.activeProviderID {
                seed.insert(provider.id)
            }
        }
        // Keep the sheet scannable: expand at most a few connected sections initially.
        if seed.count > 3 {
            var trimmed = Set<String>()
            if seed.contains(engine.activeProviderID) {
                trimmed.insert(engine.activeProviderID)
            }
            for provider in sortedProviders where seed.contains(provider.id) {
                trimmed.insert(provider.id)
                if trimmed.count >= 3 { break }
            }
            seed = trimmed
        }
        expandedProviderIDs = seed
        didSeedExpansion = true
    }

    private func expandProvidersMatchingFilter() {
        let ids = Set(visibleProviderEntries.map(\.provider.id))
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.16)) {
            expandedProviderIDs.formUnion(ids)
        }
    }

    // MARK: - Data

    private struct ProviderModelEntry {
        let provider: any LLMProvider
        let models: [String]
        let isReady: Bool
    }

    private var normalizedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private var sortedProviders: [any LLMProvider] {
        engine.availableProviders.sorted { a, b in
            let aReady = providerPriority(a)
            let bReady = providerPriority(b)
            if aReady != bReady { return aReady < bReady }
            if a.id == engine.activeProviderID { return true }
            if b.id == engine.activeProviderID { return false }
            return a.displayName.localizedCaseInsensitiveCompare(b.displayName) == .orderedAscending
        }
    }

    private func providerPriority(_ provider: any LLMProvider) -> Int {
        if provider.id == engine.activeProviderID { return 0 }
        if engine.isProviderReady(provider.id) || ProviderID.isApple(provider.id) { return 1 }
        if provider.id == ProviderID.custom { return 2 }
        return 3
    }

    private var visibleProviderEntries: [ProviderModelEntry] {
        sortedProviders.compactMap { provider in
            let models = filteredModels(for: provider)
            let ready = engine.isProviderReady(provider.id)
                || provider.id == ProviderID.custom
                || ProviderID.isApple(provider.id)
            // Hide empty providers when filtering/searching; keep unconfigured discoverable on All.
            if models.isEmpty {
                if !normalizedQuery.isEmpty || filter != .all { return nil }
                return nil
            }
            // On All with no query, still show providers that have models after catalog filter —
            // filteredModels already applies capability filter.
            _ = ready
            return ProviderModelEntry(provider: provider, models: models, isReady: ready)
        }
    }

    private func filteredModels(for provider: any LLMProvider) -> [String] {
        let models = engine.availableModels(for: provider)
        let q = normalizedQuery
        let ready = engine.isProviderReady(provider.id)
            || provider.id == ProviderID.custom
            || ProviderID.isApple(provider.id)

        return models.filter { model in
            let caps = provider.capabilities(for: model)
            guard ModelCatalogPresentation.matchesCapabilityFilter(
                filter,
                providerID: provider.id,
                modelID: model,
                caps: caps,
                providerReady: ready
            ) else { return false }

            guard !q.isEmpty else { return true }
            return model.lowercased().contains(q)
                || ModelDisplayName.friendly(model).lowercased().contains(q)
                || provider.displayName.lowercased().contains(q)
                || (ProviderBrand.companyLine(for: provider)?.lowercased().contains(q) ?? false)
        }
    }

    private func connectionStatus(for provider: any LLMProvider) -> ProviderConnectionStatus {
        if ProviderID.isApple(provider.id) {
            if provider.id == ProviderID.appleOnDevice {
                #if APPLE_FM
                return AppleModels.onDeviceAvailable ? .onDevice : .unavailable(AppleModels.onDeviceStatus)
                #else
                return .unavailable("Unavailable")
                #endif
            }
            #if APPLE_FM
            if provider.id == ProviderID.applePCC {
                return AppleModels.privateCloudAvailable
                    ? .available
                    : .unavailable(AppleModels.privateCloudStatus)
            }
            #endif
            return .available
        }
        if engine.isProviderReady(provider.id) {
            return provider.id == ProviderID.custom ? .manage : .connected
        }
        if provider.id == ProviderID.custom {
            return .manage
        }
        return .setupRequired
    }

    private func sectionTitle(for provider: any LLMProvider) -> String {
        if provider.id == ProviderID.applePCC {
            return "\(ProviderBrand.friendlyName(for: provider)) · Reasoning"
        }
        return ProviderBrand.friendlyName(for: provider)
    }

    private func sectionSubtitle(for provider: any LLMProvider, modelCount: Int) -> String {
        if let company = ProviderBrand.companyLine(for: provider),
           company.caseInsensitiveCompare(ProviderBrand.friendlyName(for: provider)) != .orderedSame {
            if ProviderID.isApple(provider.id) {
                return modelCount == 1 ? "1 on-device model" : "\(modelCount) on-device models"
            }
            return "\(company) · \(modelCount) model\(modelCount == 1 ? "" : "s")"
        }
        return modelCount == 1 ? "1 model" : "\(modelCount) models"
    }

    private func sectionFooter(for provider: any LLMProvider) -> String? {
        if provider.id == ProviderID.applePCC {
            return "Reasoning level is sent to Apple Private Cloud as ContextOptions."
        }
        return nil
    }

    private func appleModelUsable(_ providerID: String) -> Bool {
        #if APPLE_FM
        if providerID == ProviderID.appleOnDevice { return AppleModels.onDeviceAvailable }
        if providerID == ProviderID.applePCC { return AppleModels.privateCloudAvailable }
        #endif
        return true
    }

    private func appleStatusDetail(for providerID: String) -> String {
        #if APPLE_FM
        if providerID == ProviderID.appleOnDevice { return AppleModels.onDeviceStatus }
        if providerID == ProviderID.applePCC { return AppleModels.privateCloudStatus }
        #endif
        return "Unavailable on this device"
    }
}

// MARK: - Provider catalog drill-down

struct ProviderModelsDetailView: View {
    @ObservedObject var engine: AgentEngine
    @ObservedObject private var memories = ModelMemoryStore.shared
    let providerID: String
    let models: [String]
    let onSelect: (String) -> Void
    let onDetails: (String) -> Void
    var onAddKey: (() -> Void)? = nil

    private var provider: (any LLMProvider)? {
        engine.availableProviders.first { $0.id == providerID }
    }

    var body: some View {
        List {
            if let provider {
                let needsKey = AgentEngine.requiresAPIKey(provider.id) && !engine.isProviderReady(provider.id)
                Section {
                    ForEach(models, id: \.self) { model in
                        let caps = provider.capabilities(for: model)
                        let selected = engine.activeProviderID == provider.id
                            && engine.selectedModel == model
                            && !needsKey
                            && !engine.smartRoutingEnabled
                        Button {
                            onSelect(model)
                        } label: {
                            CompactModelRow(
                                title: ModelDisplayName.friendly(model),
                                description: ModelCatalogPresentation.shortDescription(
                                    providerID: provider.id,
                                    modelID: model,
                                    caps: caps
                                ),
                                badges: ModelCatalogPresentation.badges(
                                    providerID: provider.id,
                                    modelID: model,
                                    caps: caps
                                ),
                                selected: selected,
                                subdued: needsKey,
                                showsMemory: memories.hasMemory(providerID: provider.id, modelID: model)
                            )
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(selected ? Color.accentColor.opacity(0.12) : nil)
                        .contextMenu {
                            Button {
                                onDetails(model)
                            } label: {
                                Label("Model details", systemImage: "info.circle")
                            }
                        }
                    }
                } header: {
                    BellSectionHeader(
                        title: ProviderBrand.friendlyName(for: provider),
                        trailing: "\(models.count)"
                    )
                }
            }
        }
        .listStyle(.insetGrouped)
        .bellListScreen(title: provider.map { ProviderBrand.friendlyName(for: $0) } ?? "Models")
        .toolbar {
            if let onAddKey {
                ToolbarItem(placement: .primaryAction) {
                    Button("Add Key", action: onAddKey)
                }
            }
        }
    }
}

private struct ProviderConfigTarget: Identifiable {
    let id: String
}

private struct ModelDetailsTarget: Identifiable {
    var id: String { "\(providerID)|\(modelID)" }
    let providerID: String
    let modelID: String
}

private struct PendingModelSelection {
    let providerID: String
    let modelID: String
}
import SwiftUI

/// Production model selector — summary, top search, filters, collapsible providers.
struct ChatModelPickerSheet: View {
    @ObservedObject var engine: AgentEngine
    @ObservedObject private var memories = ModelMemoryStore.shared
    @ObservedObject private var recents = ModelRecentsStore.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var query = ""
    @State private var filter: ModelCapabilityFilter = .all
    @State private var expandedProviderIDs: Set<String> = []
    @State private var didSeedExpansion = false
    @State private var configureProviderID: String?
    @State private var pendingModelSelection: PendingModelSelection?
    @State private var detailsTarget: ModelDetailsTarget?
    @State private var isRefreshing = false

    /// Show a compact preview in-sheet; drill in for the rest.
    private let inlineModelLimit = 6

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ModelPickerSelectionSummary(engine: engine)
                        .listRowBackground(Color.clear)
                }

                Section {
                    SmartRoutingRow(
                        isOn: $engine.smartRoutingEnabled,
                        readinessLabel: smartRouteReadiness
                    )

                    if engine.smartRoutingEnabled {
                        Picker("Profile", selection: Binding(
                            get: { engine.routingStrategy },
                            set: { engine.routingStrategy = $0 }
                        )) {
                            ForEach(RoutingStrategy.allCases) { strategy in
                                Text(strategy.profileName).tag(strategy)
                            }
                        }
                        .pickerStyle(.menu)
                        Text(engine.routingStrategy.profileDetail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    BellSectionHeader(title: "Smart Route")
                }

                if !engine.smartRoutingEnabled, !recents.recent.isEmpty, query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Section {
                        ForEach(recents.recent) { item in
                            Button {
                                selectRecent(providerID: item.providerID, modelID: item.modelID)
                            } label: {
                                HStack(spacing: BellUI.Space.row) {
                                    ProviderLogo(providerID: item.providerID, size: .compact)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(ModelDisplayName.friendly(item.modelID))
                                            .foregroundStyle(.primary)
                                        Text(ProviderPrivacy.destinationHost(for: item.providerID))
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    Spacer(minLength: 0)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Recent \(ModelDisplayName.friendly(item.modelID))")
                        }
                    } header: {
                        BellSectionHeader(title: "Recent")
                    }
                }

                if engine.smartRoutingEnabled {
                    Section {
                        Label {
                            Text("Smart Route is active. Selecting a provider model below switches to manual mode.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } icon: {
                            Image(systemName: "sparkles")
                                .foregroundStyle(Theme.brand)
                        }
                        .listRowBackground(Theme.brand.opacity(0.08))
                    }
                }

                Section {
                    ModelPickerFilterBar(selection: $filter)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }

                if isRefreshing && visibleProviderEntries.isEmpty {
                    Section {
                        HStack(spacing: BellUI.Space.row) {
                            ProgressView()
                            Text("Loading models…")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else if visibleProviderEntries.isEmpty {
                    Section {
                        emptyState
                    }
                } else {
                    ForEach(visibleProviderEntries, id: \.provider.id) { entry in
                        providerSection(entry)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Model")
            .navigationBarTitleDisplayMode(.inline)
            #if os(iOS)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search models or providers")
            #else
            .searchable(text: $query, placement: .toolbar, prompt: "Search models or providers")
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .task {
                seedExpansionIfNeeded()
                isRefreshing = true
                await engine.refreshModels()
                isRefreshing = false
                seedExpansionIfNeeded()
            }
            .onChange(of: filter) { _, _ in
                expandProvidersMatchingFilter()
            }
            .onChange(of: query) { _, _ in
                if !normalizedQuery.isEmpty {
                    expandProvidersMatchingFilter()
                }
            }
            .sheet(item: Binding(
                get: { configureProviderID.map { ProviderConfigTarget(id: $0) } },
                set: { configureProviderID = $0?.id }
            )) { _ in
                NavigationStack {
                    ProviderManagementView(engine: engine)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Done") {
                                    applyPendingSelectionIfReady()
                                    configureProviderID = nil
                                }
                            }
                        }
                }
            }
            .onChange(of: configureProviderID) { _, newValue in
                if newValue == nil {
                    applyPendingSelectionIfReady()
                }
            }
            .sheet(item: $detailsTarget) { target in
                NavigationStack {
                    if let provider = engine.availableProviders.first(where: { $0.id == target.providerID }) {
                        ModelDetailsView(
                            provider: provider,
                            modelID: target.modelID,
                            isReady: engine.isProviderReady(provider.id) || provider.id == ProviderID.custom,
                            needsKey: AgentEngine.requiresAPIKey(provider.id) && !engine.isProviderReady(provider.id)
                        )
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Done") { detailsTarget = nil }
                            }
                        }
                    }
                }
                .presentationDetents([.medium, .large])
            }
        }
    }

    // MARK: - Empty / no results

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: BellUI.Space.compact) {
            Text(emptyTitle)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
            Text(emptySubtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if filter != .all || !normalizedQuery.isEmpty {
                Button("Clear filters") {
                    filter = .all
                    query = ""
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.interactive)
                .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, BellUI.Space.compact)
        .accessibilityElement(children: .combine)
    }

    private var emptyTitle: String {
        if !normalizedQuery.isEmpty { return "No matching models" }
        if filter == .connected { return "No connected providers" }
        return "No models in this filter"
    }

    private var emptySubtitle: String {
        if !normalizedQuery.isEmpty {
            return "Try another search, or clear filters to browse all providers."
        }
        if filter == .connected {
            return "Add an API key under a provider, then models appear here."
        }
        return "Switch filters to explore Fast, Reasoning, Coding, or Vision models."
    }

    // MARK: - Provider section

    @ViewBuilder
    private func providerSection(_ entry: ProviderModelEntry) -> some View {
        let provider = entry.provider
        let models = entry.models
        let needsKey = AgentEngine.requiresAPIKey(provider.id) && !engine.isProviderReady(provider.id)
        let status = connectionStatus(for: provider)
        let expanded = expandedProviderIDs.contains(provider.id)
        let searching = !normalizedQuery.isEmpty || filter != .all
        let visibleModels = (expanded && !searching) ? Array(models.prefix(inlineModelLimit)) : (expanded ? models : [])
        let hasMore = expanded && !searching && models.count > inlineModelLimit

        Section {
            if expanded {
                if models.isEmpty {
                    Text("No matching models")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(visibleModels, id: \.self) { model in
                        modelButton(provider: provider, model: model, needsKey: needsKey)
                    }
                    if hasMore {
                        NavigationLink {
                            ProviderModelsDetailView(
                                engine: engine,
                                providerID: provider.id,
                                models: models,
                                onSelect: { model in
                                    selectOrConfigure(
                                        provider: provider,
                                        model: model,
                                        needsKey: needsKey,
                                        ready: engine.isProviderReady(provider.id) || provider.id == ProviderID.custom,
                                        appleBlocked: !AgentEngine.requiresAPIKey(provider.id) && !appleModelUsable(provider.id)
                                    )
                                },
                                onDetails: { model in
                                    detailsTarget = ModelDetailsTarget(providerID: provider.id, modelID: model)
                                },
                                onAddKey: needsKey ? {
                                    pendingModelSelection = PendingModelSelection(providerID: provider.id, modelID: models[0])
                                    configureProviderID = provider.id
                                } : nil
                            )
                        } label: {
                            Text("See all \(models.count) models")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.interactive)
                        }
                    }
                }
            }
        } header: {
            ProviderSectionHeader(
                providerID: provider.id,
                title: sectionTitle(for: provider),
                subtitle: sectionSubtitle(for: provider, modelCount: models.count),
                status: status,
                isExpanded: expanded,
                onToggle: {
                    toggleExpanded(provider.id)
                },
                onAction: AgentEngine.requiresAPIKey(provider.id) || provider.id == ProviderID.custom
                    ? { configureProviderID = provider.id }
                    : nil
            )
            .textCase(nil)
        } footer: {
            if let note = sectionFooter(for: provider), expanded {
                Text(note)
            }
        }
    }

    @ViewBuilder
    private func modelButton(provider: any LLMProvider, model: String, needsKey: Bool) -> some View {
        let ready = engine.isProviderReady(provider.id) || provider.id == ProviderID.custom
        let selected = engine.activeProviderID == provider.id
            && engine.selectedModel == model
            && !needsKey
            && !engine.smartRoutingEnabled
        let appleBlocked = !AgentEngine.requiresAPIKey(provider.id) && !appleModelUsable(provider.id)
        let unavailable = appleBlocked || (!ready && !needsKey)
        let caps = provider.capabilities(for: model)
        let description: String = {
            if appleBlocked { return appleStatusDetail(for: provider.id) }
            if unavailable { return "Unavailable on this device" }
            return ModelCatalogPresentation.shortDescription(
                providerID: provider.id,
                modelID: model,
                caps: caps
            )
        }()
        let badges = unavailable
            ? []
            : ModelCatalogPresentation.badges(
                providerID: provider.id,
                modelID: model,
                caps: caps
            )

        Button {
            selectOrConfigure(
                provider: provider,
                model: model,
                needsKey: needsKey,
                ready: ready,
                appleBlocked: appleBlocked
            )
        } label: {
            CompactModelRow(
                title: ModelDisplayName.friendly(model),
                description: description,
                badges: badges,
                selected: selected,
                subdued: needsKey || unavailable,
                showsMemory: memories.hasMemory(providerID: provider.id, modelID: model)
            )
        }
        .buttonStyle(.plain)
        .listRowBackground(selected ? Color.accentColor.opacity(0.12) : nil)
        .accessibilityHint(needsKey ? "Opens provider setup" : (unavailable ? "" : "Selects this model"))
        .contextMenu {
            Button {
                detailsTarget = ModelDetailsTarget(providerID: provider.id, modelID: model)
            } label: {
                Label("Model details", systemImage: "info.circle")
            }
            if needsKey {
                Button {
                    pendingModelSelection = PendingModelSelection(providerID: provider.id, modelID: model)
                    configureProviderID = provider.id
                } label: {
                    Label("Add API key", systemImage: "key.fill")
                }
            }
        }
        .animation(reduceMotion ? .easeInOut(duration: 0.12) : .easeInOut(duration: 0.16), value: selected)
    }

    private var smartRouteReadiness: String {
        SmartRouteReadiness.resolve(engine: engine).label
    }

    private func selectOrConfigure(
        provider: any LLMProvider,
        model: String,
        needsKey: Bool,
        ready: Bool,
        appleBlocked: Bool
    ) {
        if needsKey {
            pendingModelSelection = PendingModelSelection(providerID: provider.id, modelID: model)
            configureProviderID = provider.id
            return
        }
        guard ready, !appleBlocked else { return }
        engine.smartRoutingEnabled = false
        engine.activeProviderID = provider.id
        engine.activeModelID = model
        recents.record(providerID: provider.id, modelID: model)
        if let lastUser = engine.transcript.last(where: { $0.role == .user })?.text {
            RoutingPreferenceStore.shared.recordOverride(prompt: lastUser, providerID: provider.id)
        }
        if let decision = engine.lastRoutingDecision {
            ReliabilityStore.shared.recordImmediateOverride()
            RoutingObservationStore.shared.recordOverride(task: decision.primaryTask, mode: decision.mode)
        }
        dismiss()
    }

    private func selectRecent(providerID: String, modelID: String) {
        guard let provider = engine.availableProviders.first(where: { $0.id == providerID }) else { return }
        let needsKey = AgentEngine.requiresAPIKey(provider.id) && !engine.isProviderReady(provider.id)
        let ready = engine.isProviderReady(provider.id) || provider.id == ProviderID.custom
        selectOrConfigure(provider: provider, model: modelID, needsKey: needsKey, ready: ready, appleBlocked: false)
    }

    private func applyPendingSelectionIfReady() {
        guard let pending = pendingModelSelection else { return }
        defer { pendingModelSelection = nil }
        guard engine.isProviderReady(pending.providerID) || pending.providerID == ProviderID.custom else {
            return
        }
        engine.smartRoutingEnabled = false
        engine.activeProviderID = pending.providerID
        engine.activeModelID = pending.modelID
        recents.record(providerID: pending.providerID, modelID: pending.modelID)
        dismiss()
    }

    // MARK: - Expansion

    private func toggleExpanded(_ providerID: String) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
            if expandedProviderIDs.contains(providerID) {
                expandedProviderIDs.remove(providerID)
            } else {
                expandedProviderIDs.insert(providerID)
            }
        }
    }

    private func seedExpansionIfNeeded() {
        guard !didSeedExpansion else { return }
        var seed = Set<String>()
        for provider in engine.availableProviders {
            let ready = engine.isProviderReady(provider.id) || provider.id == ProviderID.custom || ProviderID.isApple(provider.id)
            if ready || provider.id == engine.activeProviderID {
                seed.insert(provider.id)
            }
        }
        // Keep the sheet scannable: expand at most a few connected sections initially.
        if seed.count > 3 {
            var trimmed = Set<String>()
            if seed.contains(engine.activeProviderID) {
                trimmed.insert(engine.activeProviderID)
            }
            for provider in sortedProviders where seed.contains(provider.id) {
                trimmed.insert(provider.id)
                if trimmed.count >= 3 { break }
            }
            seed = trimmed
        }
        expandedProviderIDs = seed
        didSeedExpansion = true
    }

    private func expandProvidersMatchingFilter() {
        let ids = Set(visibleProviderEntries.map(\.provider.id))
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.16)) {
            expandedProviderIDs.formUnion(ids)
        }
    }

    // MARK: - Data

    private struct ProviderModelEntry {
        let provider: any LLMProvider
        let models: [String]
        let isReady: Bool
    }

    private var normalizedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private var sortedProviders: [any LLMProvider] {
        engine.availableProviders.sorted { a, b in
            let aReady = providerPriority(a)
            let bReady = providerPriority(b)
            if aReady != bReady { return aReady < bReady }
            if a.id == engine.activeProviderID { return true }
            if b.id == engine.activeProviderID { return false }
            return a.displayName.localizedCaseInsensitiveCompare(b.displayName) == .orderedAscending
        }
    }

    private func providerPriority(_ provider: any LLMProvider) -> Int {
        if provider.id == engine.activeProviderID { return 0 }
        if engine.isProviderReady(provider.id) || ProviderID.isApple(provider.id) { return 1 }
        if provider.id == ProviderID.custom { return 2 }
        return 3
    }

    private var visibleProviderEntries: [ProviderModelEntry] {
        sortedProviders.compactMap { provider in
            let models = filteredModels(for: provider)
            let ready = engine.isProviderReady(provider.id)
                || provider.id == ProviderID.custom
                || ProviderID.isApple(provider.id)
            // Hide empty providers when filtering/searching; keep unconfigured discoverable on All.
            if models.isEmpty {
                if !normalizedQuery.isEmpty || filter != .all { return nil }
                return nil
            }
            // On All with no query, still show providers that have models after catalog filter —
            // filteredModels already applies capability filter.
            _ = ready
            return ProviderModelEntry(provider: provider, models: models, isReady: ready)
        }
    }

    private func filteredModels(for provider: any LLMProvider) -> [String] {
        let models = engine.availableModels(for: provider)
        let q = normalizedQuery
        let ready = engine.isProviderReady(provider.id)
            || provider.id == ProviderID.custom
            || ProviderID.isApple(provider.id)

        return models.filter { model in
            let caps = provider.capabilities(for: model)
            guard ModelCatalogPresentation.matchesCapabilityFilter(
                filter,
                providerID: provider.id,
                modelID: model,
                caps: caps,
                providerReady: ready
            ) else { return false }

            guard !q.isEmpty else { return true }
            return model.lowercased().contains(q)
                || ModelDisplayName.friendly(model).lowercased().contains(q)
                || provider.displayName.lowercased().contains(q)
                || (ProviderBrand.companyLine(for: provider)?.lowercased().contains(q) ?? false)
        }
    }

    private func connectionStatus(for provider: any LLMProvider) -> ProviderConnectionStatus {
        if ProviderID.isApple(provider.id) {
            if provider.id == ProviderID.appleOnDevice {
                #if APPLE_FM
                return AppleModels.onDeviceAvailable ? .onDevice : .unavailable(AppleModels.onDeviceStatus)
                #else
                return .unavailable("Unavailable")
                #endif
            }
            #if APPLE_FM
            if provider.id == ProviderID.applePCC {
                return AppleModels.privateCloudAvailable
                    ? .available
                    : .unavailable(AppleModels.privateCloudStatus)
            }
            #endif
            return .available
        }
        if engine.isProviderReady(provider.id) {
            return provider.id == ProviderID.custom ? .manage : .connected
        }
        if provider.id == ProviderID.custom {
            return .manage
        }
        return .setupRequired
    }

    private func sectionTitle(for provider: any LLMProvider) -> String {
        if provider.id == ProviderID.applePCC {
            return "\(ProviderBrand.friendlyName(for: provider)) · Reasoning"
        }
        return ProviderBrand.friendlyName(for: provider)
    }

    private func sectionSubtitle(for provider: any LLMProvider, modelCount: Int) -> String {
        if let company = ProviderBrand.companyLine(for: provider),
           company.caseInsensitiveCompare(ProviderBrand.friendlyName(for: provider)) != .orderedSame {
            if ProviderID.isApple(provider.id) {
                return modelCount == 1 ? "1 on-device model" : "\(modelCount) on-device models"
            }
            return "\(company) · \(modelCount) model\(modelCount == 1 ? "" : "s")"
        }
        return modelCount == 1 ? "1 model" : "\(modelCount) models"
    }

    private func sectionFooter(for provider: any LLMProvider) -> String? {
        if provider.id == ProviderID.applePCC {
            return "Reasoning level is sent to Apple Private Cloud as ContextOptions."
        }
        return nil
    }

    private func appleModelUsable(_ providerID: String) -> Bool {
        #if APPLE_FM
        if providerID == ProviderID.appleOnDevice { return AppleModels.onDeviceAvailable }
        if providerID == ProviderID.applePCC { return AppleModels.privateCloudAvailable }
        #endif
        return true
    }

    private func appleStatusDetail(for providerID: String) -> String {
        #if APPLE_FM
        if providerID == ProviderID.appleOnDevice { return AppleModels.onDeviceStatus }
        if providerID == ProviderID.applePCC { return AppleModels.privateCloudStatus }
        #endif
        return "Unavailable on this device"
    }
}

// MARK: - Provider catalog drill-down

struct ProviderModelsDetailView: View {
    @ObservedObject var engine: AgentEngine
    @ObservedObject private var memories = ModelMemoryStore.shared
    let providerID: String
    let models: [String]
    let onSelect: (String) -> Void
    let onDetails: (String) -> Void
    var onAddKey: (() -> Void)? = nil

    private var provider: (any LLMProvider)? {
        engine.availableProviders.first { $0.id == providerID }
    }

    var body: some View {
        List {
            if let provider {
                let needsKey = AgentEngine.requiresAPIKey(provider.id) && !engine.isProviderReady(provider.id)
                Section {
                    ForEach(models, id: \.self) { model in
                        let caps = provider.capabilities(for: model)
                        let selected = engine.activeProviderID == provider.id
                            && engine.selectedModel == model
                            && !needsKey
                            && !engine.smartRoutingEnabled
                        Button {
                            onSelect(model)
                        } label: {
                            CompactModelRow(
                                title: ModelDisplayName.friendly(model),
                                description: ModelCatalogPresentation.shortDescription(
                                    providerID: provider.id,
                                    modelID: model,
                                    caps: caps
                                ),
                                badges: ModelCatalogPresentation.badges(
                                    providerID: provider.id,
                                    modelID: model,
                                    caps: caps
                                ),
                                selected: selected,
                                subdued: needsKey,
                                showsMemory: memories.hasMemory(providerID: provider.id, modelID: model)
                            )
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(selected ? Color.accentColor.opacity(0.12) : nil)
                        .contextMenu {
                            Button {
                                onDetails(model)
                            } label: {
                                Label("Model details", systemImage: "info.circle")
                            }
                        }
                    }
                } header: {
                    BellSectionHeader(
                        title: ProviderBrand.friendlyName(for: provider),
                        trailing: "\(models.count)"
                    )
                }
            }
        }
        .listStyle(.insetGrouped)
        .bellListScreen(title: provider.map { ProviderBrand.friendlyName(for: $0) } ?? "Models")
        .toolbar {
            if let onAddKey {
                ToolbarItem(placement: .primaryAction) {
                    Button("Add Key", action: onAddKey)
                }
            }
        }
    }
}

private struct ProviderConfigTarget: Identifiable {
    let id: String
}

private struct ModelDetailsTarget: Identifiable {
    var id: String { "\(providerID)|\(modelID)" }
    let providerID: String
    let modelID: String
}

private struct PendingModelSelection {
    let providerID: String
    let modelID: String
}
