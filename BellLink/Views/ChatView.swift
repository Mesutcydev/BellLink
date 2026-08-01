import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import ImageIO

struct ChatView: View {
    @ObservedObject var engine: AgentEngine
    @ObservedObject private var store = ConversationStore.shared
    @StateObject private var dictation = SpeechDictation()
    @SceneStorage("chat.draft") private var draft = ""
    @FocusState private var composerFocused: Bool
    @State private var showSettings = false
    @State private var showHistory = false
    @State private var showModelPicker = false
    @State private var showConnectProvider = false
    @State private var showRouterExplanation = false
    @State private var showTrustCenter = false
    @State private var showPhotoPicker = false
    @State private var showFileImporter = false
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var pendingAttachments: [Attachment] = []
    @State private var isNearBottom = true
    @State private var showJumpToLatest = false
    @State private var jumpToLatestToken = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.resolvedTheme) private var theme

    private var isCompactHeight: Bool {
        verticalSizeClass == .compact
    }

    var body: some View {
        BellWorkspaceContainer(isOpen: $showHistory) {
            chatWorkspace
        } sidebar: { progress in
            HistorySidebar(
                engine: engine,
                progress: progress,
                onClose: {
                    WorkspaceMotion.settle($showHistory, open: false, reduceMotion: reduceMotion)
                },
                onShowSettings: { showSettings = true }
            )
        }
        // The window uses a full-size content view; allow the chat canvas and
        // its glass header to occupy the titlebar safe area as well.
        .ignoresSafeArea(edges: .top)
        .sheet(isPresented: $showSettings) {
            SettingsView(engine: engine)
                .presentationBackground(Theme.canvas)
        }
        .sheet(isPresented: $showModelPicker) {
            ChatModelPickerSheet(engine: engine)
                // Opens as a half-height popup over the chat instead of a full page;
                // drag up for the full list when browsing every provider.
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(28)
                .presentationContentInteraction(.scrolls)
                .presentationBackground(.thinMaterial)
                #if os(macOS)
                // macOS does not size this sheet from presentationDetents. Without
                // an explicit content size, SwiftUI creates a tiny sheet and the
                // List rows remain in the accessibility tree but are clipped out
                // of the rendered view.
                .frame(minWidth: 620, idealWidth: 720, minHeight: 640, idealHeight: 760)
                #endif
        }
        .sheet(isPresented: $showConnectProvider) {
            ConnectProviderSheet(engine: engine, allowsSkip: true)
        }
        .sheet(isPresented: $showRouterExplanation) {
            if let decision = engine.lastRoutingDecision {
                RouterExplanationSheet(
                    decision: decision,
                    onChangeModel: { showModelPicker = true },
                    onOpenTrust: { showTrustCenter = true },
                    onAvoidModel: {
                        RoutingPreferenceStore.shared.avoidModel(
                            providerID: decision.providerID,
                            modelID: decision.modelID
                        )
                        RoutingObservationStore.shared.recordAvoidModel()
                    }
                )
                .onAppear { RoutingObservationStore.shared.recordExplainOpen() }
                .presentationBackground(.thinMaterial)
            }
        }
        .sheet(isPresented: $showTrustCenter) {
            NavigationStack {
                TrustCenterView(engine: engine)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showTrustCenter = false }
                        }
                    }
            }
        }
        .photosPicker(isPresented: $showPhotoPicker, selection: $photoItems,
                      maxSelectionCount: 5, matching: .images)
        .onChange(of: photoItems) { _, items in
            Task { await loadPhotos(items) }
        }
        .onChange(of: dictation.transcript) { _, value in
            if dictation.isRecording { draft = value }
        }
        .onChange(of: dictation.completedTranscript) { _, value in
            if let value { draft = value }
        }
        .onChange(of: dictation.isRecording) { _, recording in
            if recording { SpeechSynthesis.shared.stop() }
        }
        .onAppear { ingestShareDraftIfNeeded() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            ingestShareDraftIfNeeded()
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.item],
            allowsMultipleSelection: true
        ) { handleFileImport($0) }
    }

    private var chatWorkspace: some View {
        NavigationStack {
            GeometryReader { proxy in
                VStack(spacing: 0) {
                    chatHeader
                    // Dismiss keyboard only from transcript — never from a layer that
                    // also hosts the composer (avoids a full-bleed gesture over the inset).
                    transcript
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .layoutPriority(1)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            composerFocused = false
                            if dictation.isRecording { dictation.stop() }
                        }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background {
                    // Layer 1: chat background only — never stacked above messages/composer.
                    ChatBackgroundView(theme: theme, includeImage: true)
                        .allowsHitTesting(false)
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    VStack(spacing: 6) {
                        if showJumpToLatest {
                            jumpToLatestButton
                                .transition(reduceMotion
                                    ? .opacity
                                    : .scale(scale: 0.85).combined(with: .opacity))
                        }
                        // Hide route chrome in landscape — 14 Pro class heights leave almost no transcript.
                        if !isCompactHeight, let notice = engine.liveRerouteNotice {
                            liveRerouteBanner(notice)
                                .transition(reduceMotion
                                    ? .opacity
                                    : .opacity.combined(with: .move(edge: .bottom)))
                        }
                        if !isCompactHeight,
                           let decision = engine.lastRoutingDecision,
                           engine.smartRoutingEnabled {
                            routeBanner(decision)
                                .transition(reduceMotion
                                    ? .opacity
                                    : .opacity.combined(with: .move(edge: .bottom)))
                        }
                        // Bound long drafts and attachments against the workspace while
                        // keeping normal collapsed/focused sizes content-driven.
                        composer(availableHeight: proxy.size.height)
                    }
                    .animation(reduceMotion ? nil : Theme.snappy, value: showJumpToLatest)
                    .animation(reduceMotion ? nil : Theme.snappy, value: engine.liveRerouteNotice)
                    .zIndex(100)
                    .background {
                        BellGlassBarBackground(
                            tint: theme.toolbarBackground,
                            separator: theme.separator,
                            tintOpacity: colorScheme == .dark ? 0.22 : 0.12,
                            reduceTransparency: theme.reduceTransparency,
                            separatorEdge: .top
                        )
                    }
                }
                .zIndex(0)
            }
            .toolbar(.hidden, for: .windowToolbar)
        }
    }

    private var chatHeader: some View {
        ZStack {
            Group {
                if showsBrandWordmark {
                    Text(Theme.appShortName)
                        .font(.system(size: 13, weight: .semibold))
                } else {
                    Text(navigationTitleText)
                        .font(.system(size: 13, weight: .semibold))
                }
            }
            .lineLimit(1)
            .truncationMode(.tail)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.horizontal, 142)
            .accessibilityAddTraits(.isHeader)

            HStack(spacing: 5) {
                HStack(spacing: 2) {
                    HistoryToolbarButton(isOpen: showHistory) {
                        composerFocused = false
                        if dictation.isRecording { dictation.stop() }
                        WorkspaceMotion.settle(
                            $showHistory,
                            open: !showHistory,
                            reduceMotion: reduceMotion
                        )
                    }

                    headerIconButton(
                        "house",
                        label: "Home",
                        help: "Go to home"
                    ) {
                        goHome()
                    }
                }

                Spacer(minLength: 0)

                HStack(spacing: 5) {
                    headerIconButton(
                        "square.and.pencil",
                        label: "New Conversation",
                        help: "Start a new conversation"
                    ) {
                        startNewConversation()
                    }

                    headerIconButton(
                        "gearshape",
                        label: "Settings",
                        help: "Open Settings"
                    ) {
                        showSettings = true
                    }
                }
            }
            #if os(macOS)
            // The traffic lights live in the fixed window chrome. Keep the
            // closed chat header's leading controls clear of that group, but
            // let the header start at the revealed panel edge when the drawer
            // is open.
            .padding(.leading, showHistory ? 0 : 58)
            #endif
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        // Custom chrome (nav bar hidden) — clear Dynamic Island / notch like HistorySidebar.
        .safeAreaPadding(.top)
        .background {
            ChatHeaderScrim(theme: theme, colorScheme: colorScheme)
        }
        .foregroundStyle(theme.toolbarForeground)
    }

    private func headerIconButton(
        _ systemImage: String,
        label: String,
        help: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 14, weight: .medium))
                .frame(width: 32, height: 32)
                .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(BellToolbarIconButtonStyle())
        .accessibilityLabel(label)
        .help(help)
    }

    private func startNewConversation() {
        composerFocused = false
        if dictation.isRecording { dictation.stop() }
        engine.newChat()
        draft = ""
        pendingAttachments = []
    }

    private func goHome() {
        startNewConversation()
        if showHistory {
            WorkspaceMotion.settle($showHistory, open: false, reduceMotion: reduceMotion)
        }
    }

    private var showsBrandWordmark: Bool {
        engine.transcript.isEmpty
            || engine.conversationTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || engine.conversationTitle == Theme.appShortName
            || engine.conversationTitle == "New Conversation"
    }

    private func ingestShareDraftIfNeeded() {
        guard let text = ShareDraftInbox.consume() else { return }
        if draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            draft = text
        } else {
            draft += "\n\n" + text
        }
        composerFocused = true
    }

    private var navigationTitleText: String {
        let title = engine.conversationTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        return title.isEmpty ? Theme.appShortName : title
    }

    // MARK: - Transcript

    private var transcript: some View {
        ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 16) {
                            if engine.transcript.isEmpty {
                                // Stays inside the scroll view so keyboard avoidance
                                // still lifts the composer on an empty chat.
                                emptyState
                                    .frame(maxWidth: .infinity)
                                    .containerRelativeFrame(.vertical) { height, _ in
                                        max(height - 24, 0)
                                    }
                                    .transition(reduceMotion
                                        ? .opacity
                                        : .opacity.combined(with: .scale(scale: 0.98)))
                            }
                            ForEach(engine.transcript) { message in
                                MessageBubble(
                                    message: message,
                                    engine: engine,
                                    isStreaming: engine.isRunning
                                        && message.id == engine.transcript.last?.id
                                        && message.role == .assistant
                                )
                                .id(message.id)
                                .appearOnScroll()
                                .transition(reduceMotion
                                            ? .opacity
                                            : (message.role == .user
                                                ? .asymmetric(
                                                    insertion: .move(edge: .bottom)
                                                        .combined(with: .opacity)
                                                        .combined(with: .scale(scale: 0.96)),
                                                    removal: .opacity)
                                                : .asymmetric(
                                                    insertion: .move(edge: .bottom).combined(with: .opacity),
                                                    removal: .opacity)))
                            }

                            if engine.isRunning {
                                workingRow
                                    .id("working")
                            }

                            if let error = engine.lastError {
                                Text(error)
                                    .font(.ui(13))
                                    .foregroundStyle(Theme.danger)
                                    .padding(.horizontal, 4)
                                    .id("error")
                                    .transition(reduceMotion
                                        ? .opacity
                                        : .opacity.combined(with: .move(edge: .bottom)))
                                    .modifier(ErrorShake(trigger: error, reduceMotion: reduceMotion))
                            }

                            Color.clear
                                .frame(height: 1)
                                .id("bottom")
                                .onAppear {
                                    isNearBottom = true
                                    showJumpToLatest = false
                                }
                                .onDisappear {
                                    isNearBottom = false
                                    if engine.isRunning {
                                        showJumpToLatest = true
                                    }
                                }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .animation(reduceMotion ? nil : Theme.snappy, value: engine.lastError)
                    .onChange(of: engine.transcript.count) { _, _ in
                        guard isNearBottom else {
                            showJumpToLatest = true
                            return
                        }
                        withAnimation(reduceMotion ? nil : Theme.snappy) {
                            proxy.scrollTo("bottom", anchor: .bottom)
                        }
                    }
                    .onChange(of: engine.transcript.last?.text) { _, _ in
                        guard isNearBottom else {
                            showJumpToLatest = engine.isRunning
                            return
                        }
                        proxy.scrollTo("bottom", anchor: .bottom)
                    }
                    .onChange(of: engine.isRunning) { _, running in
                        if !running { showJumpToLatest = false }
                    }
                    .onChange(of: jumpToLatestToken) { _, _ in
                        isNearBottom = true
                        showJumpToLatest = false
                        withAnimation(reduceMotion ? nil : Theme.snappy) {
                            proxy.scrollTo("bottom", anchor: .bottom)
                        }
                    }
        }
    }

    private var jumpToLatestButton: some View {
        Button {
            jumpToLatestToken &+= 1
        } label: {
            Label("Latest", systemImage: "arrow.down")
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(.regularMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.75))
        }
        .buttonStyle(.plain)
        .padding(.bottom, 2)
        .accessibilityLabel("Jump to latest message")
    }

    private var emptyState: some View {
        EmptyChatState(
            needsProvider: !engine.hasAnyConnectedProvider,
            isComposerExpanded: composerFocused
                || !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !pendingAttachments.isEmpty,
            onConnect: { showConnectProvider = true },
            onOpenSettings: { showSettings = true },
            onUseStarter: { prompt in
                draft = prompt
                composerFocused = true
            }
        )
    }

    private var workingRow: some View {
        HStack(spacing: 8) {
            TypingIndicator()
            Text(engine.statusMessage.replacingOccurrences(of: "…", with: ""))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let elapsed = Int(context.date.timeIntervalSince(engine.statusChangedAt))
                if elapsed > 0 {
                    Text("· \(elapsed)s")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(engine.statusMessage)
    }

    private func liveRerouteBanner(_ notice: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "arrow.triangle.2.circlepath")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.orange)
                .accessibilityHidden(true)
            Text(notice)
                .font(.caption)
                .foregroundStyle(.primary)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            Button("Dismiss") {
                engine.liveRerouteNotice = nil
            }
            .font(.caption.weight(.semibold))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.ultraThinMaterial)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(notice)
        .padding(.horizontal, 12)
    }

    private func routeBanner(_ decision: RoutingDecision) -> some View {
        Button {
            showRouterExplanation = true
        } label: {
            HStack(spacing: 8) {
                ProviderLogoView(
                    providerID: decision.providerID,
                    size: .small,
                    presentation: .routingNode,
                    accessibilityHidden: true
                )
                VStack(alignment: .leading, spacing: 1) {
                    Text(ModelDisplayName.friendly(decision.modelID))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text("\(ProviderBrand.friendlyName(forID: decision.providerID)) · \(decision.mode.composerLabel)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background {
                Capsule(style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay {
                        Capsule(style: .continuous)
                            .fill(GlassChrome.tint(for: colorScheme, reduceTransparency: false).opacity(0.85))
                    }
                    .overlay {
                        Capsule(style: .continuous)
                            .strokeBorder(GlassChrome.border(for: colorScheme), lineWidth: 0.7)
                    }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(ProviderBrand.friendlyName(forID: decision.providerID)), \(ModelDisplayName.friendly(decision.modelID)), \(decision.mode.composerLabel)")
        .accessibilityHint("Shows why this route was chosen")
    }

    // MARK: - Composer

    private func composer(availableHeight: CGFloat) -> some View {
        ChatCommandComposer(
            engine: engine,
            dictation: dictation,
            draft: $draft,
            pendingAttachments: $pendingAttachments,
            availableHeight: availableHeight,
            focused: $composerFocused,
            onAttachPhoto: { showPhotoPicker = true },
            onAttachFile: { showFileImporter = true },
            onShowModelPicker: { showModelPicker = true },
            onSend: send,
            onRequestConnect: {
                composerFocused = false
                showConnectProvider = true
            }
        )
    }

    private func send() {
        if engine.isRunning {
            engine.cancel()
            return
        }
        if !engine.hasAnyConnectedProvider {
            showConnectProvider = true
            return
        }
        if !engine.smartRoutingEnabled && !engine.isProviderReady(engine.activeProviderID) {
            showConnectProvider = true
            return
        }
        let text = draft
        let attachments = pendingAttachments
        draft = ""
        pendingAttachments = []
        engine.send(text, attachments: attachments)
    }

    private func loadPhotos(_ items: [PhotosPickerItem]) async {
        guard !items.isEmpty else { return }
        var added: [Attachment] = []
        for (index, item) in items.enumerated() {
            guard pendingAttachments.count + added.count < AttachmentSecurity.maxCount else {
                engine.lastError = "Too many attachments (max \(AttachmentSecurity.maxCount))."
                break
            }
            guard let data = try? await item.loadTransferable(type: Data.self) else { continue }
            guard let attachment = await Task.detached(priority: .userInitiated, operation: {
                Self.normalizedPhotoAttachment(data: data, index: index + 1)
            }).value else {
                engine.lastError = "Could not process photo \(index + 1)."
                continue
            }
            if attachment.data.count > AgentEngine.maxAttachmentBytes {
                engine.lastError = "Photo \(index + 1) is too large (max 12 MB)."
                continue
            }
            let pendingBytes = pendingAttachments.reduce(0) { $0 + $1.data.count }
            let addedBytes = added.reduce(0) { $0 + $1.data.count }
            guard pendingBytes + addedBytes + attachment.data.count <= AttachmentSecurity.maxTotalBytes else {
                engine.lastError = "Attachments are too large in total (max 32 MB)."
                break
            }
            added.append(attachment)
        }
        pendingAttachments.append(contentsOf: added)
        photoItems = []
    }

    private func handleFileImport(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            engine.lastError = error.localizedDescription
        case .success(let urls):
            Task { await loadFiles(urls) }
        }
    }

    private func loadFiles(_ urls: [URL]) async {
        for url in urls {
            guard pendingAttachments.count < AttachmentSecurity.maxCount else {
                engine.lastError = "Too many attachments (max \(AttachmentSecurity.maxCount))."
                return
            }
            let result = await Task.detached(priority: .userInitiated) {
                Self.readImportedAttachment(from: url)
            }.value
            switch result {
            case .failure(let failure):
                engine.lastError = failure.message
            case .success(let attachment):
                let totalBytes = pendingAttachments.reduce(attachment.data.count) {
                    $0 + $1.data.count
                }
                guard totalBytes <= AttachmentSecurity.maxTotalBytes else {
                    engine.lastError = "Attachments are too large in total (max 32 MB)."
                    return
                }
                pendingAttachments.append(attachment)
            }
        }
    }

    nonisolated private static func readImportedAttachment(
        from url: URL
    ) -> Result<Attachment, AttachmentImportFailure> {
        let filename = url.lastPathComponent
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        if let values = try? url.resourceValues(forKeys: [.fileSizeKey]),
           let size = values.fileSize,
           size > AttachmentSecurity.maxBytes {
            return .failure(.init(message: "\(filename) is too large (max 12 MB)."))
        }
        guard let data = try? Data(contentsOf: url) else {
            return .failure(.init(message: "Could not read \(filename)."))
        }
        guard data.count <= AttachmentSecurity.maxBytes else {
            return .failure(.init(message: "\(filename) is too large (max 12 MB)."))
        }
        let mime = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType
            ?? "application/octet-stream"
        guard AttachmentSecurity.isAllowedMIME(mime, filename: filename) else {
            return .failure(.init(message: "File type not allowed: \(filename)"))
        }
        return .success(Attachment(filename: filename, mimeType: mime, data: data))
    }

    nonisolated static func normalizedPhotoAttachment(
        data: Data,
        index: Int
    ) -> Attachment? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 4096
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(
            source,
            0,
            options as CFDictionary
        ) else {
            return nil
        }

        let uiImage = UIImage(cgImage: image)
        let hasAlpha: Bool
        switch image.alphaInfo {
        case .first, .last, .premultipliedFirst, .premultipliedLast:
            hasAlpha = true
        case .none, .noneSkipFirst, .noneSkipLast, .alphaOnly:
            hasAlpha = false
        @unknown default:
            hasAlpha = false
        }

        if hasAlpha, let encoded = uiImage.pngData() {
            return Attachment(
                filename: "photo-\(index).png",
                mimeType: "image/png",
                data: encoded
            )
        }
        guard let encoded = uiImage.jpegData(compressionQuality: 0.9) else {
            return nil
        }
        return Attachment(
            filename: "photo-\(index).jpg",
            mimeType: "image/jpeg",
            data: encoded
        )
    }
}

private struct AttachmentImportFailure: Error, Sendable {
    let message: String
}

// MARK: - Header scrim

/// Shared glass chrome with a short canvas fade so scrolling content remains legible.
private struct ChatHeaderScrim: View {
    let theme: ResolvedTheme
    let colorScheme: ColorScheme

    var body: some View {
        ZStack {
            BellTitlebarGlassBackground(
                tint: theme.toolbarBackground,
                separator: theme.separator,
                tintOpacity: colorScheme == .dark ? 0.12 : 0.07,
                reduceTransparency: theme.reduceTransparency
            )

            switch theme.backgroundConfig.kind {
            case .none, .solid:
                LinearGradient(
                    stops: [
                        .init(color: theme.chatBackground.opacity(0.08), location: 0),
                        .init(color: theme.chatBackground.opacity(0.04), location: 0.75),
                        .init(color: theme.chatBackground.opacity(0), location: 1),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            case .gradient, .image:
                // Artwork keeps showing through; only darken/lighten enough to read.
                LinearGradient(
                    colors: colorScheme == .dark
                        ? [Color.black.opacity(0.12), Color.black.opacity(0)]
                        : [Color.white.opacity(0.12), Color.white.opacity(0)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        }
        .ignoresSafeArea(edges: .top)
        .allowsHitTesting(false)
    }
}

// MARK: - Empty state

private struct EmptyChatStarter: Identifiable, Hashable {
    enum Tone: Hashable {
        case cool
        case warm
        case sage

        var icon: Color {
            switch self {
            case .cool: return Theme.softPeriwinkle
            case .warm: return Theme.brandYellowStrong
            case .sage: return Theme.softSage
            }
        }
    }

    let id: String
    let title: String
    let subtitle: String
    let prompt: String
    let symbol: String
    let tone: Tone

    static let defaults: [EmptyChatStarter] = [
        EmptyChatStarter(
            id: "clarify",
            title: "Make this clearer",
            subtitle: "Tighten wording",
            prompt: "Rewrite this so it’s clearer and more direct:\n\n",
            symbol: "text.badge.checkmark",
            tone: .cool
        ),
        EmptyChatStarter(
            id: "plan",
            title: "Plan the next steps",
            subtitle: "Break it down",
            prompt: "Break this into a short plan with concrete next steps:\n\n",
            symbol: "list.bullet.rectangle",
            tone: .warm
        ),
        EmptyChatStarter(
            id: "decide",
            title: "Help me decide",
            subtitle: "Compare options",
            prompt: "Compare the options and recommend one, with trade-offs:\n\n",
            symbol: "arrow.left.arrow.right",
            tone: .sage
        ),
    ]
}

private struct EmptyChatState: View {
    var needsProvider: Bool
    /// When the composer is focused or holding a draft, starter chips yield space —
    /// one job per section: writing, not picking a prompt.
    var isComposerExpanded: Bool
    var onConnect: () -> Void
    var onOpenSettings: () -> Void
    var onUseStarter: (String) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.resolvedTheme) private var theme
    @State private var appeared = false

    var body: some View {
        Group {
            if needsProvider {
                EmptyChatProviderState(
                    onConnect: onConnect,
                    onOpenSettings: onOpenSettings
                )
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared ? 0 : (reduceMotion ? 0 : 10))
            } else {
                starterSection
                    // Composer owns the lower canvas while focused — starters
                    // yield by fading and sliding up (one job: writing).
                    .opacity(appeared && !isComposerExpanded ? 1 : 0)
                    .offset(y: {
                        if !appeared { return reduceMotion ? 0 : 12 }
                        return isComposerExpanded ? (reduceMotion ? 0 : -18) : 0
                    }())
                    .allowsHitTesting(appeared && !isComposerExpanded)
                    .accessibilityHidden(isComposerExpanded)
            }
        }
        .frame(maxWidth: 600, maxHeight: .infinity, alignment: .center)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .padding(.horizontal, 20)
        .animation(
            reduceMotion ? .easeOut(duration: 0.14) : .easeOut(duration: 0.22),
            value: isComposerExpanded
        )
        .onAppear {
            guard !appeared else { return }
            if reduceMotion {
                appeared = true
            } else {
                withAnimation(.spring(response: 0.42, dampingFraction: 0.9)) {
                    appeared = true
                }
            }
        }
    }

    private var starterSection: some View {
        VStack(spacing: 16) {
            VStack(spacing: 8) {
                BellLinkBrandMark(size: .standard, showsBacking: true, animatesIdle: true)

                Text("BELL LINK ROUTER")
                    .font(.system(size: 10.5, weight: .semibold))
                    .tracking(1.0)
                    .foregroundStyle(theme.secondaryLabel)

                Text("What are we working on?")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(theme.assistantBubbleForeground)
                    .multilineTextAlignment(.center)

                Text("Start with a task and Bell Link will choose the best available model.")
                    .font(.system(size: 13))
                    .foregroundStyle(theme.secondaryLabel)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 470)
            }

            VStack(spacing: 9) {
                ForEach(Array(EmptyChatStarter.defaults.enumerated()), id: \.element.id) { index, starter in
                    EmptyChatStarterCard(starter: starter, onUseStarter: onUseStarter)
                        .opacity(appeared ? 1 : 0)
                        .offset(y: appeared ? 0 : (reduceMotion ? 0 : CGFloat(6 + index * 4)))
                        .animation(
                            reduceMotion
                                ? nil
                                : .spring(response: 0.42, dampingFraction: 0.9).delay(0.05 + Double(index) * 0.05),
                            value: appeared
                        )
                }
            }
        }
    }
}

private struct EmptyChatStarterCard: View {
    let starter: EmptyChatStarter
    let onUseStarter: (String) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.resolvedTheme) private var theme
    @State private var isHovered = false

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.5)
            onUseStarter(starter.prompt)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: starter.symbol)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(starter.tone.icon.opacity(0.88))
                    .frame(width: 36, height: 36)
                    .background(starter.tone.icon.opacity(0.095), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(starter.tone.icon.opacity(isHovered ? 0.22 : 0.08), lineWidth: 0.65)
                    }

                VStack(alignment: .leading, spacing: 2) {
                    Text(starter.title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(theme.assistantBubbleForeground)
                    Text(starter.subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(theme.secondaryLabel)
                }

                Spacer(minLength: 0)

                Image(systemName: "arrow.up.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(theme.assistantBubbleForeground.opacity(isHovered ? 0.78 : 0.42))
                    .frame(width: 26, height: 26)
                    .offset(x: isHovered ? 2 : 0)
            }
            .padding(.horizontal, 13)
            .frame(height: 60)
        }
        .buttonStyle(.plain)
        // Keep the card body neutral; supporting colors belong to the small
        // icon treatment so the empty state reads as one calm system.
        .bellSurface(
            .interactive,
            cornerRadius: 14,
            tint: theme.chipFill.opacity(isHovered ? 1.22 : 1)
        )
        .offset(y: isHovered && !reduceMotion ? -1 : 0)
        .shadow(color: isHovered ? Color.black.opacity(0.055) : .clear, radius: 8, y: 3)
        .animation(.easeOut(duration: 0.18), value: isHovered)
        .onHover { hovering in
            isHovered = hovering
        }
        .accessibilityHint("Puts a starter prompt in the message field")
    }
}

private struct EmptyChatProviderState: View {
    let onConnect: () -> Void
    let onOpenSettings: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            BellLinkBrandMark(size: .standard)

            VStack(spacing: 8) {
                Text("Connect a provider to begin")
                    .font(.title2.weight(.semibold))
                    .multilineTextAlignment(.center)

                Text("Add your API key for OpenAI, Anthropic, Gemini, or another supported provider. Bell Link stores credentials in Keychain and sends requests directly to your selected provider.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 560)
            }

            VStack(spacing: 10) {
                Button("Connect a provider", action: onConnect)
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.interactive)
                    .controlSize(.large)
                    .frame(width: 220)
                    .accessibilityHint("Opens provider setup")

                Button("Open Settings", action: onOpenSettings)
                    .buttonStyle(.link)
                    .controlSize(.large)
            }

            Label("Stored in Keychain on this Mac", systemImage: "lock.fill")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: 560)
        .accessibilityElement(children: .contain)
    }
}

private struct EmptyChatStarterButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

// MARK: - Message bubble

struct MessageBubble: View {
    let message: ChatMessage
    @ObservedObject var engine: AgentEngine
    var isStreaming = false
    @Environment(\.resolvedTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: message.role == .user ? .trailing : .leading, spacing: 8) {
            if message.role == .user {
                userBubble
            } else {
                assistantBubble
            }
        }
        .frame(maxWidth: .infinity, alignment: message.role == .user ? .trailing : .leading)
    }

    private var userBubble: some View {
        VStack(alignment: .trailing, spacing: 8) {
            if !message.attachments.isEmpty {
                ForEach(message.attachments) { att in
                    if att.isImage, let ui = UIImage(data: att.data) {
                        Image(uiImage: ui)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: 220, maxHeight: 280)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .clipped()
                    }
                }
            }
            if !message.text.isEmpty {
                Text(message.text)
                    .font(.body)
                    .foregroundStyle(theme.userBubbleForeground)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(
                        theme.userBubbleBackground,
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                    )
            }
        }
        .frame(maxWidth: 320, alignment: .trailing)
        .clipped()
    }

    private var usesImageBackground: Bool {
        theme.backgroundConfig.kind == .image && theme.backgroundImage != nil
    }

    private var assistantSurface: Color {
        if usesImageBackground {
            return theme.chatBackground.opacity(theme.reduceTransparency ? 0.92 : 0.78)
        }
        return theme.assistantBubbleBackground
    }

    private var assistantBubble: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                AssistantResponseHeader(isStreaming: isStreaming)

                if !message.toolEvents.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(message.toolEvents) { event in
                                ToolEventRow(event: event)
                            }
                        }
                    }
                }
                if !message.text.isEmpty {
                    MarkdownMessage(text: message.text, streaming: isStreaming)
                        .font(.body)
                        .foregroundStyle(theme.assistantBubbleForeground)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background {
                let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
                ZStack {
                    shape.fill(assistantSurface)
                    shape.fill(theme.chipFill.opacity(usesImageBackground ? 0.28 : 0.62))
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(theme.separator.opacity(0.72), lineWidth: 0.75)
            }
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

            if !isStreaming, !message.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                ResponseActionBar(message: message, engine: engine)
                    .padding(.top, 12)
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .opacity.combined(with: .move(edge: .top))
                    )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .clipped()
    }
}

private struct AssistantResponseHeader: View {
    let isStreaming: Bool
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "sparkles")
                .font(.caption.weight(.semibold))
                .foregroundStyle(theme.accent)
                .accessibilityHidden(true)

            Text("MODEL RESPONSE")
                .font(.caption2.weight(.semibold))
                .tracking(0.7)
                .foregroundStyle(theme.secondaryLabel)

            Spacer(minLength: 0)

            if isStreaming {
                ProgressView()
                    .controlSize(.mini)
                    .tint(theme.accent)
                    .accessibilityLabel("Generating response")
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct ToolEventRow: View {
    let event: ToolEvent
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        HStack(spacing: 6) {
            icon
            Text(event.summary)
                .font(.mono(11))
                .foregroundStyle(theme.secondaryLabel)
                .lineLimit(1)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 10)
        .background(theme.chipFill, in: Capsule())
        .overlay(Capsule().strokeBorder(theme.separator, lineWidth: 1))
        .fixedSize()
        .motion(Theme.snappy, value: event.status)
    }

    @ViewBuilder private var icon: some View {
        switch event.status {
        case .running: ProgressView().controlSize(.mini)
        case .success: Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.ok).font(.footnote)
        case .failure: Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.danger).font(.footnote)
        }
    }
}

extension String {
    var asMarkdown: AttributedString {
        (try? AttributedString(
            markdown: self,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
        ?? AttributedString(self)
    }
}

struct MarkdownMessage: View {
    let text: String
    var streaming = false
    @Environment(\.resolvedTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if streaming {
                HStack(alignment: .bottom, spacing: 1) {
                    Text(verbatim: text)
                        .foregroundStyle(theme.assistantBubbleForeground)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                    StreamingCursor(reduceMotion: reduceMotion)
                }
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(stableDisplayValues(MarkdownParser.parse(text))) { item in
                        MarkdownBlockView(block: item.value)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct StreamingCursor: View {
    let reduceMotion: Bool
    @State private var visible = true

    var body: some View {
        RoundedRectangle(cornerRadius: 1)
            .fill(Color.primary.opacity(0.6))
            .frame(width: 2, height: 14)
            .opacity(visible ? 1 : 0)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true)) {
                    visible = false
                }
            }
            .accessibilityHidden(true)
    }
}

enum MarkdownBlock: Hashable {
    case paragraph(String)
    case heading(level: Int, content: String)
    case unorderedList([String])
    case orderedList([String])
    case code(language: String?, content: String)
    case quote(String)
    case divider
    case table(headers: [String], rows: [[String]])
}

enum MarkdownParser {
    static func parse(_ source: String) -> [MarkdownBlock] {
        let lines = source.components(separatedBy: .newlines)
        var result: [MarkdownBlock] = []
        var paragraph: [String] = []
        var index = 0

        func flushParagraph() {
            let content = paragraph
                .joined(separator: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !content.isEmpty {
                result.append(.paragraph(content))
            }
            paragraph.removeAll(keepingCapacity: true)
        }

        func appendUnordered(_ item: String) {
            if case .unorderedList(let existing)? = result.last {
                result[result.count - 1] = .unorderedList(existing + [item])
            } else {
                result.append(.unorderedList([item]))
            }
        }

        func appendOrdered(_ item: String) {
            if case .orderedList(let existing)? = result.last {
                result[result.count - 1] = .orderedList(existing + [item])
            } else {
                result.append(.orderedList([item]))
            }
        }

        while index < lines.count {
            let line = lines[index]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.hasPrefix("```") {
                flushParagraph()
                let languageText = String(trimmed.dropFirst(3))
                    .trimmingCharacters(in: .whitespaces)
                let language = languageText.isEmpty ? nil : languageText
                var codeLines: [String] = []
                index += 1
                while index < lines.count {
                    let candidate = lines[index]
                    if candidate.trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                        break
                    }
                    codeLines.append(candidate)
                    index += 1
                }
                result.append(.code(language: language, content: codeLines.joined(separator: "\n")))
                index += 1
                continue
            }

            if let table = parseTable(lines: lines, startingAt: index) {
                flushParagraph()
                result.append(.table(headers: table.headers, rows: table.rows))
                index = table.nextIndex
                continue
            }

            if trimmed.isEmpty {
                flushParagraph()
                index += 1
                continue
            }

            if isDivider(trimmed) {
                flushParagraph()
                result.append(.divider)
                index += 1
                continue
            }

            if trimmed.first == "#" {
                let level = trimmed.prefix(while: { $0 == "#" }).count
                let remainder = String(trimmed.dropFirst(level))
                if remainder.first?.isWhitespace == true {
                    flushParagraph()
                    result.append(
                        .heading(
                            level: min(level, 3),
                            content: remainder.trimmingCharacters(in: .whitespaces)
                        )
                    )
                    index += 1
                    continue
                }
            }

            if let item = unorderedItem(from: trimmed) {
                flushParagraph()
                appendUnordered(item)
                index += 1
                continue
            }

            if let item = orderedItem(from: trimmed) {
                flushParagraph()
                appendOrdered(item)
                index += 1
                continue
            }

            if trimmed.hasPrefix(">") {
                flushParagraph()
                var quoteLines: [String] = []
                while index < lines.count {
                    let quoteCandidate = lines[index].trimmingCharacters(in: .whitespaces)
                    guard quoteCandidate.hasPrefix(">") else { break }
                    quoteLines.append(
                        String(quoteCandidate.dropFirst())
                            .trimmingCharacters(in: .whitespaces)
                    )
                    index += 1
                }
                result.append(.quote(quoteLines.joined(separator: " ")))
                continue
            }

            paragraph.append(trimmed)
            index += 1
        }

        flushParagraph()
        return result
    }

    private static func unorderedItem(from line: String) -> String? {
        guard line.count >= 2 else { return nil }
        let prefix = line.prefix(2)
        guard prefix == "- " || prefix == "* " || prefix == "+ " else { return nil }
        return String(line.dropFirst(2))
    }

    private static func orderedItem(from line: String) -> String? {
        let digits = line.prefix(while: \.isNumber)
        guard !digits.isEmpty else { return nil }
        let remainder = line.dropFirst(digits.count)
        guard remainder.hasPrefix(". ") || remainder.hasPrefix(") ") else { return nil }
        return String(remainder.dropFirst(2))
    }

    private static func isDivider(_ line: String) -> Bool {
        let compact = line.filter { !$0.isWhitespace }
        guard compact.count >= 3, let first = compact.first, "-*_".contains(first) else {
            return false
        }
        return compact.allSatisfy { $0 == first }
    }

    private static func parseTable(
        lines: [String],
        startingAt index: Int
    ) -> (headers: [String], rows: [[String]], nextIndex: Int)? {
        guard index + 1 < lines.count,
              let headers = tableCells(from: lines[index]),
              let separator = tableCells(from: lines[index + 1]),
              headers.count == separator.count,
              separator.allSatisfy(isTableSeparator)
        else {
            return nil
        }

        var rows: [[String]] = []
        var cursor = index + 2
        while cursor < lines.count, let cells = tableCells(from: lines[cursor]) {
            var normalized = Array(cells.prefix(headers.count))
            if normalized.count < headers.count {
                normalized.append(contentsOf: repeatElement("", count: headers.count - normalized.count))
            }
            rows.append(normalized)
            cursor += 1
        }
        return (headers, rows, cursor)
    }

    private static func tableCells(from line: String) -> [String]? {
        guard line.contains("|") else { return nil }
        var body = line.trimmingCharacters(in: .whitespaces)
        if body.hasPrefix("|") { body.removeFirst() }
        if body.hasSuffix("|") { body.removeLast() }
        let cells = body
            .split(separator: "|", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        return cells.count >= 2 ? cells : nil
    }

    private static func isTableSeparator(_ cell: String) -> Bool {
        let compact = cell.filter { !$0.isWhitespace }
        let dashes = compact.trimmingCharacters(in: CharacterSet(charactersIn: ":"))
        return dashes.count >= 3 && dashes.allSatisfy { $0 == "-" }
    }
}

private struct MarkdownBlockView: View {
    let block: MarkdownBlock
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        switch block {
        case .code(let language, let content):
            CodeBlockView(code: content, language: language)

        case .heading(let level, let content):
            Text(content.asMarkdown)
                .font(
                    level <= 1
                        ? .title3.weight(.bold)
                        : (level == 2 ? .headline : .subheadline.weight(.semibold))
                )
                .foregroundStyle(theme.assistantBubbleForeground)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, level <= 2 ? 2 : 0)

        case .unorderedList(let items):
            MarkdownList(items: items, ordered: false)

        case .orderedList(let items):
            MarkdownList(items: items, ordered: true)

        case .paragraph(let content):
            Text(content.asMarkdown)
                .foregroundStyle(theme.assistantBubbleForeground)
                .lineSpacing(3)
                .tint(theme.accent)
                .fixedSize(horizontal: false, vertical: true)

        case .quote(let content):
            MarkdownQuote(content: content)

        case .divider:
            HStack(spacing: 8) {
                Capsule()
                    .fill(theme.accent)
                    .frame(width: 20, height: 2)
                Rectangle()
                    .fill(theme.separator)
                    .frame(height: 0.75)
            }
            .accessibilityHidden(true)

        case .table(let headers, let rows):
            MarkdownTable(headers: headers, rows: rows)
        }
    }
}

private struct MarkdownList: View {
    let items: [String]
    let ordered: Bool
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            ForEach(stableDisplayValues(items)) { row in
                HStack(alignment: .firstTextBaseline, spacing: 9) {
                    if ordered {
                        Text("\(row.index + 1)")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(theme.accentOnAccent)
                            .frame(width: 20, height: 20)
                            .background(theme.accent, in: Circle())
                            .accessibilityHidden(true)
                    } else {
                        Circle()
                            .fill(theme.accent)
                            .frame(width: 6, height: 6)
                            .padding(.horizontal, 7)
                            .accessibilityHidden(true)
                    }

                    Text(row.value.asMarkdown)
                        .foregroundStyle(theme.assistantBubbleForeground)
                        .lineSpacing(3)
                        .tint(theme.accent)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

private struct MarkdownQuote: View {
    let content: String
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Capsule()
                .fill(theme.accent)
                .frame(width: 3)
                .accessibilityHidden(true)
            Text(content.asMarkdown)
                .font(.callout)
                .italic()
                .foregroundStyle(theme.assistantBubbleForeground.opacity(0.88))
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 9)
        .padding(.horizontal, 11)
        .background(theme.chipFill.opacity(0.72), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private struct MarkdownTable: View {
    let headers: [String]
    let rows: [[String]]
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                tableRow(headers, header: true, shaded: false)
                ForEach(stableDisplayValues(rows)) { row in
                    tableRow(
                        row.value,
                        header: false,
                        shaded: row.index.isMultiple(of: 2)
                    )
                }
            }
        }
        .background(theme.chipFill.opacity(0.46))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(theme.separator.opacity(0.9), lineWidth: 0.75)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .contain)
    }

    private func tableRow(_ cells: [String], header: Bool, shaded: Bool) -> some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(headers.indices, id: \.self) { column in
                Text((column < cells.count ? cells[column] : "").asMarkdown)
                    .font(header ? .caption.weight(.bold) : .caption)
                    .foregroundStyle(
                        header ? theme.assistantBubbleForeground : theme.assistantBubbleForeground.opacity(0.88)
                    )
                    .lineSpacing(2)
                    .frame(width: columnWidths[column], alignment: .leading)
                    .padding(.horizontal, 10)
                    .padding(.vertical, header ? 9 : 10)
                    .background(
                        header
                            ? theme.accent.opacity(0.12)
                            : (shaded ? theme.chipFill.opacity(0.58) : Color.clear)
                    )
            }
        }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(theme.separator.opacity(0.72))
                .frame(height: 0.5)
        }
    }

    private var columnWidths: [CGFloat] {
        headers.indices.map { column in
            let contents = [headers[column]] + rows.map {
                column < $0.count ? $0[column] : ""
            }
            let longest = contents.map(\.count).max() ?? 8
            return min(max(CGFloat(longest) * 6.6 + 8, 92), 220)
        }
    }
}

/// Opaque, clipped code surface so theme artwork cannot read through.
private struct CodeBlockView: View {
    let code: String
    let language: String?
    @Environment(\.resolvedTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(language?.uppercased() ?? "CODE")
                    .font(.caption2.weight(.semibold))
                    .tracking(0.6)
                    .foregroundStyle(GlassChrome.tertiaryText(for: colorScheme))
                Spacer(minLength: 0)
                Button {
                    UIPasteboard.general.string = SecretRedactor.redact(code)
                } label: {
                    Label("Copy", systemImage: "doc.on.doc")
                        .font(.caption2.weight(.semibold))
                        .labelStyle(.iconOnly)
                        .foregroundStyle(GlassChrome.tertiaryText(for: colorScheme))
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Copy code")
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)

            ScrollView(.horizontal, showsIndicators: false) {
                Text(code)
                    .font(.system(.footnote, design: .monospaced))
                    .foregroundStyle(theme.codeForeground)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(theme.codeBackground.opacity(colorScheme == .dark ? 0.92 : 1))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(GlassChrome.border(for: colorScheme), lineWidth: 0.7)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .compositingGroup()
    }
}

private struct ErrorShake: ViewModifier, Animatable {
    var trigger: String
    var reduceMotion: Bool
    @State private var shakes = 0

    var animatableData: CGFloat {
        get { CGFloat(shakes) }
        set { shakes = Int(newValue) }
    }

    func body(content: Content) -> some View {
        content
            .offset(x: (reduceMotion || shakes == 0) ? 0 : sin(animatableData * .pi * 4) * 3)
            .onChange(of: trigger) { _, _ in
                guard !reduceMotion else { return }
                withAnimation(.linear(duration: 0.3)) {
                    shakes += 1
                }
            }
    }
}

#Preview("Empty Chat") {
    ChatView(engine: AgentEngine())
}

#Preview("Empty Chat · Dark") {
    ChatView(engine: AgentEngine())
        .preferredColorScheme(.dark)
}
