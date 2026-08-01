import SwiftUI

/// Bottom chat composer — compact when idle, expands upward when focused.
struct ChatCommandComposer: View {
    @ObservedObject var engine: AgentEngine
    @ObservedObject var dictation: SpeechDictation
    @Binding var draft: String
    @Binding var pendingAttachments: [Attachment]
    var availableHeight: CGFloat
    @FocusState.Binding var focused: Bool
    var onAttachPhoto: () -> Void
    var onAttachFile: () -> Void
    var onShowModelPicker: () -> Void
    var onSend: () -> Void
    var onRequestConnect: (() -> Void)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.resolvedTheme) private var theme

    @StateObject private var presentation = ComposerPresentationController()
    @ObservedObject private var modelRecents = ModelRecentsStore.shared

    @State private var sendHapticTick = 0
    @State private var stopHapticTick = 0
    @State private var micHapticTick = 0
    @State private var attachHapticTick = 0
    @State private var modelHapticTick = 0
    @State private var lastSentDraftFingerprint = ""
    @State private var recordingSeed = ""

    private var hasConnectedProvider: Bool {
        engine.hasAnyConnectedProvider
    }

    private var isUnavailable: Bool {
        presentation.state == .unavailable
    }

    private var ink: Color {
        colorScheme == .dark ? Color.white.opacity(0.94) : Color.primary
    }

    private var placeholderColor: Color {
        colorScheme == .dark ? Color.white.opacity(0.42) : Color.secondary
    }

    private var controlFill: Color {
        colorScheme == .dark ? Color.white.opacity(0.075) : Color.black.opacity(0.06)
    }

    private var controlStroke: Color {
        colorScheme == .dark ? Color.white.opacity(0.055) : Color.black.opacity(0.08)
    }

    private var labelColor: Color {
        colorScheme == .dark ? Color.white.opacity(0.82) : Color.primary.opacity(0.85)
    }

    private var placeholder: String {
        if isUnavailable {
            return "Connect a provider to send a message"
        }
        return "Follow up…"
    }

    private var composerActive: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !pendingAttachments.isEmpty
    }

    private var draftIsEmpty: Bool {
        draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var showsVoiceControl: Bool {
        ComposerControlPolicy.showsVoiceControl(
            draftIsEmpty: draftIsEmpty,
            isRunning: engine.isRunning,
            isUnavailable: isUnavailable
        )
    }

    private var canSendOrStop: Bool {
        if isUnavailable { return false }
        if engine.isRunning { return true }
        return composerActive
    }

    private var modelReady: Bool {
        engine.smartRoutingEnabled || engine.isProviderReady(engine.activeProviderID)
    }

    private var toolsSupported: Bool {
        engine.activeProvider.capabilities(for: engine.selectedModel).supportsTools
    }

    private var isLandscape: Bool {
        verticalSizeClass == .compact
    }

    private var resolvedHeight: CGFloat {
        presentation.resolvedHeight(
            hasAttachments: !pendingAttachments.isEmpty,
            availableHeight: max(availableHeight, 1),
            isLandscape: isLandscape
        )
    }

    private var editorHeight: CGFloat {
        presentation.editorHeight(
            availableHeight: max(availableHeight, 1),
            hasAttachments: !pendingAttachments.isEmpty,
            isLandscape: isLandscape
        )
    }

    private var cornerRadius: CGFloat {
        ComposerMetrics.cornerRadius(expanded: presentation.isVisuallyExpanded)
    }

    private var composerActivity: ComposerActivity {
        if dictation.isRecording { return .recording }
        switch engine.state {
        case .preparing: return .preparing
        case .requestingModel: return .thinking
        case .receivingModel: return .streaming
        case .executingTool: return .tool
        case .idle, .completed, .failed, .cancelled:
            return focused || !draftIsEmpty ? .focused : .idle
        }
    }

    private var morphAnimation: Animation? {
        if reduceMotion { return .easeOut(duration: 0.16) }
        return .spring(response: 0.34, dampingFraction: 0.86, blendDuration: 0.08)
    }

    var body: some View {
        VStack(spacing: 8) {
            if engine.sessionCostUSD > 0 {
                ComposerSessionCostStrip(
                    sessionCostUSD: engine.sessionCostUSD,
                    spendCapUSD: engine.spendCapUSD,
                    reduceMotion: reduceMotion
                )
            }

            composerCard

            if let err = dictation.lastError {
                Text(err)
                    .font(.caption2)
                    .foregroundStyle(Theme.danger)
                    .padding(.horizontal, 4)
                    .accessibilityLabel("Dictation error: \(err)")
            }
        }
        .padding(.horizontal, ComposerMetrics.horizontalMargin)
        .padding(.top, 4)
        .padding(.bottom, 4)
        .animation(morphAnimation, value: presentation.state)
        .animation(morphAnimation, value: resolvedHeight)
        .animation(reduceMotion ? .easeOut(duration: 0.12) : .smooth(duration: 0.18), value: pendingAttachments.count)
        .sensoryFeedback(.impact(flexibility: .solid, intensity: 0.7), trigger: sendHapticTick)
        .sensoryFeedback(.impact(flexibility: .rigid, intensity: 0.75), trigger: stopHapticTick)
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.55), trigger: micHapticTick)
        .sensoryFeedback(.selection, trigger: attachHapticTick)
        .sensoryFeedback(.selection, trigger: modelHapticTick)
        .onAppear { syncPresentation() }
        .onChange(of: focused) { _, newValue in
            if !hasConnectedProvider, newValue {
                focused = false
                onRequestConnect?()
                return
            }
            syncPresentation()
        }
        .onChange(of: engine.isRunning) { _, _ in syncPresentation() }
        .onChange(of: engine.connectedProviderIDs) { _, ids in
            if ids.isEmpty {
                focused = false
                if dictation.isRecording { dictation.stop() }
            }
            syncPresentation()
        }
        .onChange(of: dictation.isRecording) { _, recording in
            if recording {
                recordingSeed = draft
            }
            syncPresentation()
        }
        .onChange(of: draftIsEmpty) { _, _ in syncPresentation() }
        .onChange(of: draft) { _, newValue in
            if newValue.isEmpty, lastSentDraftFingerprint.isEmpty == false {
                presentation.didSend(stillFocused: focused)
                lastSentDraftFingerprint = ""
            }
        }
    }

    private func syncPresentation() {
        presentation.sync(
            focused: focused,
            isRunning: engine.isRunning,
            isRecording: dictation.isRecording,
            draftIsEmpty: draftIsEmpty,
            hasConnectedProvider: hasConnectedProvider
        )
    }

    // MARK: - Card

    private var composerCard: some View {
        ComposerSurface(
            cornerRadius: cornerRadius,
            activity: composerActivity,
            reduceTransparency: reduceTransparency,
            colorScheme: colorScheme,
            isolation: theme.composerBackground,
            isUnavailable: isUnavailable,
            isFocused: focused
        ) {
            ZStack {
                // Recording overlays instead of replacing: unmounting the editor would
                // tear down the focused text field and thrash the presentation state.
                editingBody
                    .opacity(presentation.state == .recording ? 0 : 1)
                    .allowsHitTesting(presentation.state != .recording)

                if presentation.state == .recording {
                    recordingBody
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: resolvedHeight, alignment: .bottom)
        }
        .contentShape(Rectangle())
        // The whole card is the text target, not just the glyphs. Padding, the gap
        // beside the placeholder and the empty area under a short draft all focus the
        // editor; child buttons still win their own hits.
        .onTapGesture {
            guard !isUnavailable else {
                onRequestConnect?()
                return
            }
            guard presentation.state != .recording, !focused else { return }
            focused = true
        }
        .modifier(UnavailableComposerAccessibility(isUnavailable: isUnavailable))
    }

    /// Collapsed and expanded share one tree. The text editor must keep a single
    /// structural slot: rebuilding it on focus drops first responder, which flips
    /// the presentation state back and spins the view graph forever.
    private var editingBody: some View {
        let expanded = presentation.showsExpandedEditor

        return VStack(spacing: 0) {
            if !pendingAttachments.isEmpty {
                ComposerAttachmentStrip(
                    attachments: $pendingAttachments,
                    controlFill: controlFill
                )
                    .padding(.horizontal, ComposerMetrics.textSidePadding)
                    .padding(.vertical, ComposerMetrics.attachmentRowVerticalPadding)
                    .frame(height: ComposerMetrics.attachmentRowHeight)
            }

            HStack(alignment: .center, spacing: ComposerMetrics.controlSpacing) {
                if !expanded && !isUnavailable {
                    attachAndToolsMenu
                }

                ComposerTextEditor(
                    draft: $draft,
                    focused: $focused,
                    placeholder: placeholder,
                    editorHeight: editorHeight,
                    ink: ink,
                    placeholderColor: placeholderColor,
                    accent: Theme.brand,
                    isEnabled: !isUnavailable,
                    presentation: presentation
                )
                .layoutPriority(1)

                if !expanded && !isUnavailable {
                    if showsVoiceControl {
                        voiceButton
                    }

                    primaryActionButton
                }
            }
            .padding(.horizontal, ComposerMetrics.textSidePadding)
            .padding(.top, expanded ? ComposerMetrics.editorTopPadding : ComposerMetrics.controlRowPadding)
            .padding(.bottom, expanded ? ComposerMetrics.editorBottomPadding : ComposerMetrics.controlRowPadding)

            if expanded {
                expandedControlRow
            }
        }
    }

    private var expandedControlRow: some View {
        HStack(alignment: .center, spacing: ComposerMetrics.controlSpacing) {
            attachAndToolsMenu

            ComposerModelPickerButton(
                title: modelControlTitle,
                subtitle: isLandscape ? nil : reasoningSuffix,
                isReady: modelReady,
                ink: ink,
                showsSmartRouteChrome: engine.smartRoutingEnabled,
                compact: isLandscape && engine.smartRoutingEnabled
            ) {
                ComposerQuickModelMenu(
                    smartRoutingEnabled: engine.smartRoutingEnabled,
                    routingStrategy: engine.routingStrategy,
                    recentModels: quickRecentModels,
                    activeProviderTitle: engine.activeProvider.displayName,
                    activeProviderModels: activeProviderQuickModels,
                    onSelectRouting: selectQuickRoute,
                    onSelectModel: selectQuickModel,
                    onBrowseAll: browseAllModels
                )
            }
            .accessibilityLabel(modelAccessibilityLabel)
            .accessibilityValue(modelAccessibilityValue)
            .layoutPriority(-1)

            // Leading group only — deliberately kept at the opposite end from Send so
            // dismissing the keyboard can never be mistaken for sending. Driven by the
            // focus binding, which invalidates the view; the controller's copy does not.
            if focused {
                hideKeyboardButton
            }

            Spacer(minLength: 0)

            if showsVoiceControl {
                voiceButton
            }

            primaryActionButton
        }
        .padding(.horizontal, ComposerMetrics.textSidePadding)
        .padding(.bottom, ComposerMetrics.controlRowPadding)
    }

    private var voiceButton: some View {
        ComposerVoiceButton(
            isRecording: dictation.isRecording,
            ink: ink,
            fill: controlFill,
            reduceMotion: reduceMotion,
            action: {
                toggleDictation()
            }
        )
    }

    private func toggleDictation() {
        micHapticTick &+= 1
        let seed = draft
        Task { @MainActor in
            await dictation.toggle(appendingTo: seed)
        }
    }

    private var primaryActionButton: some View {
        ComposerPrimaryActionButton(
            isRunning: engine.isRunning,
            canSend: canSendOrStop,
            reduceMotion: reduceMotion,
            action: handlePrimaryAction
        )
    }

    private var recordingBody: some View {
        VoiceRecordingControls(
            ink: ink,
            controlFill: controlFill,
            reduceMotion: reduceMotion,
            onCancel: {
                dictation.stop()
                draft = recordingSeed
                focused = false
            },
            onConfirm: {
                dictation.stop()
                focused = true
            }
        )
    }

    private func handlePrimaryAction() {
        if isUnavailable {
            onRequestConnect?()
            return
        }
        if engine.isRunning {
            stopHapticTick &+= 1
        } else {
            sendHapticTick &+= 1
            lastSentDraftFingerprint = draft
        }
        if dictation.isRecording { dictation.stop() }
        onSend()
    }

    private var hideKeyboardButton: some View {
        Button {
            focused = false
        } label: {
            Image(systemName: "keyboard.chevron.compact.down")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(labelColor)
                .frame(width: ComposerMetrics.controlSize, height: ComposerMetrics.controlSize)
                .background(controlFill, in: Circle())
                .overlay {
                    Circle()
                        .strokeBorder(controlStroke, lineWidth: 0.7)
                }
                .contentShape(Circle())
        }
        .buttonStyle(ComposerCircularButtonStyle())
        .accessibilityLabel("Hide keyboard")
    }

    // MARK: - Attach + tools

    private var attachAndToolsMenu: some View {
        Menu {
            Button {
                attachHapticTick &+= 1
                onAttachPhoto()
            } label: {
                Label("Photo Library", systemImage: "photo.on.rectangle")
            }
            Button {
                attachHapticTick &+= 1
                onAttachFile()
            } label: {
                Label("Choose File", systemImage: "doc")
            }

            Divider()

            if toolsSupported {
                Toggle(isOn: $engine.toolsEnabled) {
                    Label("Tools", systemImage: "wrench.and.screwdriver")
                }
            } else {
                Label("Tools unavailable for this model", systemImage: "wrench.and.screwdriver")
            }

            if engine.smartRoutingEnabled {
                Section("Smart Route") {
                    ForEach(RoutingStrategy.allCases) { strategy in
                        Button {
                            engine.routingStrategy = strategy
                        } label: {
                            HStack {
                                Text(SmartRouteMode.from(strategy: strategy).composerLabel)
                                if engine.routingStrategy == strategy {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }
            }
        } label: {
            ZStack {
                Circle()
                    .fill(controlFill)
                    .overlay {
                        Circle()
                            .strokeBorder(controlStroke, lineWidth: 0.7)
                    }
                    .frame(
                        width: ComposerMetrics.secondaryControlVisualSize,
                        height: ComposerMetrics.secondaryControlVisualSize
                    )

                Image(systemName: "plus")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(labelColor)
            }
            .frame(width: ComposerMetrics.controlSize, height: ComposerMetrics.controlSize)
            .contentShape(Circle())
        }
        .buttonStyle(ComposerCircularButtonStyle())
        .accessibilityLabel("Add attachment")
        .accessibilityHint("Choose a photo or file. Tools options available in menu.")
        .accessibilityValue(toolsMenuAccessibilityValue)
    }

    private var toolsMenuAccessibilityValue: String {
        if !toolsSupported { return "Tools unavailable" }
        return engine.toolsEnabled ? "Tools on" : "Tools off"
    }

    // MARK: - Model labels

    private var quickRecentModels: [QuickModelChoice] {
        Array(
            modelRecents.recent.lazy.compactMap { recent -> QuickModelChoice? in
                guard engine.availableProviders.contains(where: {
                    $0.id == recent.providerID && engine.isProviderReady($0.id)
                }) else {
                    return nil
                }
                return QuickModelChoice(
                    providerID: recent.providerID,
                    modelID: recent.modelID,
                    isSelected: !engine.smartRoutingEnabled
                        && engine.activeProviderID == recent.providerID
                        && engine.selectedModel == recent.modelID
                )
            }.prefix(5)
        )
    }

    private var activeProviderQuickModels: [QuickModelChoice] {
        let models = engine.availableModels(for: engine.activeProvider)
        let selected = engine.selectedModel
        var ordered = models.filter { $0 != selected }
        ordered.insert(selected, at: 0)
        return ordered.prefix(6).map {
            QuickModelChoice(
                providerID: engine.activeProvider.id,
                modelID: $0,
                isSelected: !engine.smartRoutingEnabled && $0 == selected
            )
        }
    }

    private func selectQuickRoute(_ strategy: RoutingStrategy) {
        modelHapticTick &+= 1
        engine.routingStrategy = strategy
        engine.smartRoutingEnabled = true
    }

    private func browseAllModels() {
        modelHapticTick &+= 1
        onShowModelPicker()
    }

    private func selectQuickModel(_ choice: QuickModelChoice) {
        guard let provider = engine.availableProviders.first(where: {
            $0.id == choice.providerID
        }) else {
            return
        }
        guard engine.isProviderReady(provider.id) || provider.id == ProviderID.custom else {
            onShowModelPicker()
            return
        }
        modelHapticTick &+= 1
        engine.smartRoutingEnabled = false
        engine.activeProviderID = provider.id
        engine.activeModelID = choice.modelID
        modelRecents.record(providerID: provider.id, modelID: choice.modelID)
    }

    private var modelControlTitle: String {
        if engine.smartRoutingEnabled {
            return SmartRouteMode.from(strategy: engine.routingStrategy).composerLabel
        }
        if isAppleReasoningProvider {
            return appleProviderShortName
        }
        return ModelDisplayName.friendly(engine.selectedModel)
    }

    private var reasoningSuffix: String? {
        guard !engine.smartRoutingEnabled else { return nil }
        guard isAppleReasoningProvider else { return nil }
        let level = engine.selectedModel.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !level.isEmpty else { return nil }
        return level
    }

    private var isAppleReasoningProvider: Bool {
        engine.activeProviderID == "apple-pcc"
    }

    private var appleProviderShortName: String {
        if engine.activeProvider.displayName.localizedCaseInsensitiveContains("Private Cloud") {
            return "Private Cloud"
        }
        return ModelDisplayName.shortFriendly(engine.activeProvider.displayName)
    }

    private var modelAccessibilityLabel: String {
        let provider = engine.availableProviders.first { $0.id == engine.activeProviderID }?.displayName
            ?? engine.activeProviderID
        if engine.smartRoutingEnabled {
            let mode = SmartRouteMode.from(strategy: engine.routingStrategy).composerLabel
            return "\(provider), \(mode)"
        }
        if let reasoning = reasoningSuffix {
            return "\(provider), reasoning \(reasoning)"
        }
        return "\(provider), \(engine.selectedModel)"
    }

    private var modelAccessibilityValue: String {
        if engine.smartRoutingEnabled {
            return SmartRouteMode.from(strategy: engine.routingStrategy).composerLabel
        }
        if modelReady {
            if let reasoning = reasoningSuffix {
                return "\(ModelDisplayName.friendly(engine.selectedModel)), \(reasoning)"
            }
            return engine.selectedModel
        }
        return "\(engine.selectedModel), setup required"
    }

}

private struct ComposerAttachmentStrip: View {
    @Binding var attachments: [Attachment]
    let controlFill: Color

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(attachments) { attachment in
                    attachmentChip(attachment)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Attachments")
    }

    private func attachmentChip(_ attachment: Attachment) -> some View {
        ZStack(alignment: .topTrailing) {
            if attachment.isImage, let image = UIImage(data: attachment.data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(
                        width: ComposerMetrics.attachmentChipHeight,
                        height: ComposerMetrics.attachmentChipHeight
                    )
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                VStack(spacing: 2) {
                    Image(systemName: "doc.fill")
                        .foregroundStyle(Theme.brand)
                    Text(attachment.filename)
                        .font(.caption2.monospaced())
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                }
                .frame(width: 68, height: ComposerMetrics.attachmentChipHeight)
                .background(
                    controlFill,
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                )
            }

            Button {
                attachments.removeAll { $0.id == attachment.id }
            } label: {
                ZStack(alignment: .topTrailing) {
                    Color.clear
                    Image(systemName: "xmark.circle.fill")
                        .font(.body)
                        .foregroundStyle(.white, .black.opacity(0.55))
                        .padding(4)
                }
                .frame(
                    width: ComposerMetrics.controlSize,
                    height: ComposerMetrics.controlSize
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove \(attachment.filename)")
        }
    }
}

private struct ComposerSessionCostStrip: View {
    let sessionCostUSD: Double
    let spendCapUSD: Double
    let reduceMotion: Bool

    private var isNearCap: Bool {
        spendCapUSD > 0 && sessionCostUSD >= spendCapUSD * 0.9
    }

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 6) {
                Text(costLabel)
                    .font(.caption.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(isNearCap ? Color.orange : Color.secondary)
                    .contentTransition(.numericText(value: sessionCostUSD))
                Spacer(minLength: 0)
            }
            if spendCapUSD > 0 {
                ProgressView(value: min(max(sessionCostUSD / spendCapUSD, 0), 1))
                    .progressViewStyle(.linear)
                    .tint(isNearCap ? .orange : Theme.interactive)
                    .frame(height: 2)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background {
            Capsule(style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay {
                    Capsule(style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.7)
                }
        }
        .compositingGroup()
        .animation(reduceMotion ? nil : .smooth(duration: 0.18), value: sessionCostUSD)
        .accessibilityLabel(
            String(
                localized: "Session cost \(formattedSessionCost)",
                comment: "Accessibility label for the estimated cost of the current chat session."
            )
        )
    }

    private var costLabel: String {
        if spendCapUSD > 0 {
            let formattedCap = spendCapUSD.formatted(
                .currency(code: "USD").precision(.fractionLength(0...3))
            )
            return String(
                localized: "Session \(formattedSessionCost) · \(formattedCap) cap",
                comment: "Compact session cost label followed by the configured spending cap."
            )
        }
        return String(
            localized: "Session \(formattedSessionCost)",
            comment: "Compact label for the estimated cost of the current chat session."
        )
    }

    private var formattedSessionCost: String {
        sessionCostUSD.formatted(
            .currency(code: "USD").precision(.fractionLength(3))
        )
    }
}

struct ComposerCircularButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

private struct UnavailableComposerAccessibility: ViewModifier {
    let isUnavailable: Bool

    func body(content: Content) -> some View {
        if isUnavailable {
            content
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Connect a provider to send a message")
                .accessibilityAddTraits(.isButton)
                .accessibilityHint("Opens provider setup")
        } else {
            content.accessibilityElement(children: .contain)
        }
    }
}
