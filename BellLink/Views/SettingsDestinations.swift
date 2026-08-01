import SwiftUI

// MARK: - Appearance

struct AppearanceSettingsView: View {
    @ObservedObject private var themeManager = ThemeManager.shared
    @State private var showResetConfirm = false
    /// Legacy deep-link from Settings “Accent” row — opens Theme Studio.
    var scrollToAccent: Bool = false
    @State private var pushThemeStudio = false

    var body: some View {
        Form {
            Section {
                Picker(selection: Binding(
                    get: { themeManager.appearanceMode },
                    set: { themeManager.appearanceMode = $0 }
                )) {
                    ForEach(ThemeMode.allCases) { mode in
                        Text(mode.label).tag(mode)
                    }
                } label: {
                    EmptyView()
                }
                .labelsHidden()
                .pickerStyle(.inline)
            } header: {
                Text("App Appearance")
            } footer: {
                Text("System follows Light or Dark from iOS Settings. Theme Studio colors still provide separate light and dark palettes.")
            }

            Section {
                NavigationLink {
                    ThemeStudioView(manager: themeManager)
                } label: {
                    LabeledContent("Theme Studio", value: themeManager.appliedTheme.name)
                }
                NavigationLink {
                    ChatBackgroundEditorView(manager: themeManager)
                } label: {
                    LabeledContent("Chat Background", value: themeManager.appliedTheme.background.kind.label)
                }
            } header: {
                Text("Customize")
            } footer: {
                Text("Edit semantic roles like Chat Background and User Message. Brand pepper artwork is never recolored.")
            }

            Section {
                Button("Reset Appearance", role: .destructive) {
                    showResetConfirm = true
                }
            } footer: {
                Text("Restores Bell Link colors, System appearance, and clears a custom chat photo.")
            }
        }
        .bellFormScreen(title: "Appearance")
        .navigationDestination(isPresented: $pushThemeStudio) {
            ThemeStudioView(manager: themeManager)
        }
        .onAppear {
            if scrollToAccent {
                pushThemeStudio = true
            }
        }
        .confirmationDialog(
            "Reset Appearance?",
            isPresented: $showResetConfirm,
            titleVisibility: .visible
        ) {
            Button("Reset Appearance", role: .destructive) {
                themeManager.resetAppearance()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This restores the Bell Link preset, System appearance, and removes a custom chat background image from this device.")
        }
    }
}

// MARK: - Instructions editor

struct InstructionsEditorView: View {
    @ObservedObject var engine: AgentEngine
    @ObservedObject private var memories = ModelMemoryStore.shared
    @State private var draft = ""
    @FocusState private var editorFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(ModelDisplayName.friendly(engine.selectedModel))
                        .font(.subheadline.weight(.semibold))
                    Text("\(engine.activeProvider.displayName) · system prompt")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text("\(draft.count)/\(ModelMemoryStore.maxCharacters)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(draft.count > ModelMemoryStore.maxCharacters - 100
                                     ? Theme.danger : .secondary)
            }
            .padding(.horizontal, Theme.Spacing.md)
            .padding(.vertical, Theme.Spacing.sm)

            TextEditor(text: $draft)
                .focused($editorFocused)
                .font(.body)
                .padding(.horizontal, Theme.Spacing.sm)
                .scrollContentBackground(.hidden)
                .background(Theme.canvas)
                .onChange(of: draft) { _, newValue in
                    if newValue.count > ModelMemoryStore.maxCharacters {
                        draft = String(newValue.prefix(ModelMemoryStore.maxCharacters))
                    }
                }

            HStack {
                if memories.hasMemory(providerID: engine.activeProviderID, modelID: engine.selectedModel)
                    || !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button("Clear", role: .destructive) {
                        draft = ""
                        save()
                    }
                }
                Spacer()
                Button("Save") {
                    save()
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.interactive)
            }
            .padding(Theme.Spacing.md)
            .background(Theme.surface)
        }
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
        .bellFormScreen(title: "Instructions")
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { editorFocused = false }
            }
        }
        .onAppear {
            draft = memories.memory(
                providerID: engine.activeProviderID,
                modelID: engine.selectedModel
            )
            editorFocused = true
        }
        .onDisappear { save() }
    }

    private func save() {
        _ = memories.setMemory(
            draft,
            providerID: engine.activeProviderID,
            modelID: engine.selectedModel
        )
        let toolCapable = engine.toolsEnabled
            && engine.activeProvider.capabilities(for: engine.selectedModel).supportsTools
        engine.ensureSystemPrompt(
            toolsEnabled: toolCapable,
            providerID: engine.activeProviderID,
            modelID: engine.selectedModel
        )
    }
}

// MARK: - Data & Privacy

struct DataPrivacyView: View {
    @ObservedObject var store: ConversationStore
    @ObservedObject var engine: AgentEngine

    var body: some View {
        List {
            Section {
                Label {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("API keys in Keychain")
                        Text(ProviderPrivacy.keychainSummary)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "key.fill")
                }

                Label {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Direct-to-provider routing")
                        Text("Bell Link never proxies conversations. Your device calls the provider endpoint for each request.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "arrow.up.forward.app")
                }

                Label {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Attachments")
                        Text("Images and files are sent only with the message to the selected provider. They are not uploaded to Bell Link servers.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "paperclip")
                }

                Label {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Custom endpoints")
                        Text("OpenAI-compatible base URLs you configure receive your key and prompts. Only use hosts you trust (local Ollama/LM Studio, private relays).")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "exclamationmark.triangle")
                }
            } header: {
                BellSectionHeader(title: "How Bell Link handles data")
            }

            Section {
                if ConversationStore.supportsICloudChatSync {
                    Label(
                        store.iCloudChatSyncEnabled
                            ? "Chats sync to iCloud Drive when available"
                            : "Chats stay on-device (file-protected)",
                        systemImage: store.iCloudChatSyncEnabled ? "icloud.and.arrow.up" : "lock.doc"
                    )
                } else {
                    Label("Chats stay on-device (file-protected)", systemImage: "lock.doc")
                }
                Label("Preferences may sync via iCloud Key-Value storage", systemImage: "icloud")
                Label("Secrets redacted before chat save and when copying/sharing", systemImage: "eye.slash")
                if ConversationStore.supportsICloudChatSync, !store.iCloudAvailable {
                    Label("iCloud Drive chat mirror unavailable with current entitlements/sign-in", systemImage: "icloud.slash")
                        .foregroundStyle(.secondary)
                }
            } header: {
                BellSectionHeader(title: "On this device")
            }

            Section {
                destinationRow(for: engine.activeProviderID)
                if engine.smartRoutingEnabled {
                    Text("Auto-routing may choose another connected provider per message. Destination always matches that provider.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } header: {
                BellSectionHeader(title: "Current destination")
            } footer: {
                Text("Transparent by design: you can inspect which host will receive the next request.")
            }
        }
        .listStyle(.insetGrouped)
        .bellListScreen(title: "Privacy & Routing")
    }

    private func destinationRow(for providerID: String) -> some View {
        LabeledContent("Active path") {
            Text(ProviderPrivacy.destinationHost(for: providerID))
                .font(.footnote.weight(.medium))
                .multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - About

struct AboutBellLinkView: View {
    var body: some View {
        List {
            Section {
                LabeledContent("App", value: Theme.appDisplayName)
                LabeledContent("Version") {
                    Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
                }
            } header: {
                BellSectionHeader(title: "App")
            }
            Section {
                Link(destination: URL(string: "https://mesut.uk/apps/belllink")!) {
                    BellNavigationRow(title: "Website", systemImage: "safari", showsChevron: true)
                }
                Link(destination: URL(string: "https://mesut.uk/apps/belllink/support")!) {
                    BellNavigationRow(title: "Support", systemImage: "questionmark.circle", showsChevron: true)
                }
            } header: {
                BellSectionHeader(title: "Links")
            }
        }
        .listStyle(.insetGrouped)
        .bellListScreen(title: "About Bell Link")
    }
}
