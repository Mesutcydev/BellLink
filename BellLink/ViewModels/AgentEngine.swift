import Foundation
import SwiftUI
#if os(iOS)
import UIKit
#endif

enum AgentState: String, Codable {
    case idle
    case preparing
    case requestingModel
    case receivingModel
    case executingTool
    case completed
    case failed
    case cancelled

    var isActive: Bool {
        switch self {
        case .idle, .completed, .failed, .cancelled: return false
        case .preparing, .requestingModel, .receivingModel, .executingTool: return true
        }
    }

    var displayLabel: String {
        switch self {
        case .idle: return "Ready"
        case .preparing: return "Preparing…"
        case .requestingModel: return "Thinking…"
        case .receivingModel: return "Working…"
        case .executingTool: return "Running tool…"
        case .completed: return "Done"
        case .failed: return "Failed"
        case .cancelled: return "Cancelled"
        }
    }
}

/// Chat agent: multi-provider streaming, tool loop, and smart routing.
@MainActor
final class AgentEngine: ObservableObject {
    static let maxAttachmentBytes = AttachmentSecurity.maxBytes

    @Published var transcript: [ChatMessage] = []
    @Published var isRunning = false
    @Published var state: AgentState = .idle {
        didSet {
            isRunning = state.isActive
            if statusMessage != state.displayLabel {
                statusMessage = state.displayLabel
                statusChangedAt = Date()
            }
            // No long-running background model sessions — only a brief cleanup task if needed.
            if !state.isActive {
                endBackgroundTask()
            }
        }
    }
    @Published var statusMessage = "Ready"
    @Published var lastError: String?
    /// Smart Route decision — single source of truth for explain / banner / fallbacks.
    @Published var lastRoutingDecision: RoutingDecision?
    /// User-visible Live Reroute notice (cleared on next successful send start).
    @Published var liveRerouteNotice: String?
    private let contextPlanner = ContextPlanner()
    private let ttftGate = TTFTProgressGate()
    /// History after context planning for the active stream (does not rewrite stored history).
    private var routedHistory: [LLMMessage] = []
    /// Set when the in-flight stream produced meaningful content (MainActor mirror of gate).
    private var streamHasMeaningfulContent = false
    @Published var fetchedModels: [String: [String]] = [:]
    /// Running estimated spend for the current conversation (USD).
    @Published var sessionCostUSD: Double = 0
    /// Display title for the open conversation (provisional, then LLM-summarized).
    @Published var conversationTitle = ""
    /// BYOK providers with a Keychain credential — published so SwiftUI never re-queries SecItem in body.
    @Published private(set) var connectedProviderIDs: Set<String> = []

    private(set) var statusChangedAt = Date()
    private var history: [LLMMessage] = []
    private var runTask: Task<Void, Never>?
    private var titleTask: Task<Void, Never>?
    private var runGeneration = 0
    private(set) var conversationID = UUID()
    private var titleSummarized = false
    private var currentPartialText = ""
    private var lastTranscriptStreamPublish = Date.distantPast
    private var lastPublishedStreamUTF8Count = -1
    private var backgroundTask: UIBackgroundTaskIdentifier = .invalid
    private var isAppActive = true
    private var didRequestNotificationAuth = false

    private static let streamPublishMinInterval: TimeInterval = 1.0 / 30.0
    private static let maxToolRounds = 12

    @AppStorage("activeProviderID") var activeProviderID = "anthropic"
    @AppStorage("activeModelID") var activeModelID = ""
    @AppStorage("smartRoutingEnabled") var smartRoutingEnabled = false
    @AppStorage("routingStrategy") var routingStrategyRaw = RoutingStrategy.balanced.rawValue
    @AppStorage("smartRoutingAllowList") private var allowListRaw = ""
    @AppStorage("customBaseURL") var customBaseURL = "https://api.openai.com/v1"
    @AppStorage("customModel") var customModel = "gpt-4o-mini"
    @AppStorage("toolsEnabled") var toolsEnabled = true
    @AppStorage("tool.currentTime.enabled") var currentTimeToolEnabled = true
    @AppStorage("tool.calculator.enabled") var calculatorToolEnabled = true
    @AppStorage("tool.webSearch.enabled") var webSearchToolEnabled = true
    @AppStorage("tool.urlReader.enabled") var urlReaderToolEnabled = false
    /// Soft cap on a conversation's estimated spend; 0 disables.
    @AppStorage("spendCapUSD") private var storedSpendCapUSD: Double = 5.0
    var spendCapUSD: Double {
        get { storedSpendCapUSD }
        set { storedSpendCapUSD = newValue; objectWillChange.send() }
    }

    init() {
        let center = NotificationCenter.default
        center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.isAppActive = true }
        }
        center.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.isAppActive = false }
        }
        // Disconnect providers when leaving the foreground — no background model traffic.
        center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.disconnectForBackground() }
        }
        isAppActive = UIApplication.shared.applicationState == .active
        // Keychain reads can block on macOS while the security daemon decrypts
        // synchronizable items. Warm the cache away from the main actor, then
        // publish the result so the first window is not held behind SecItemCopyMatching.
        Task { @MainActor [weak self] in
            await Task.detached(priority: .utility) {
                ProviderCredentials.warmKnownProviders()
            }.value
            self?.refreshConnectedProviders()
        }
        // Don't prompt for notifications at launch — Settings / Ready can ask later.
    }

    var routingStrategy: RoutingStrategy {
        get { RoutingStrategy.fromStored(routingStrategyRaw) }
        set { routingStrategyRaw = newValue.rawValue }
    }

    /// Provider list is read many times per view update; rebuilding the whole set
    /// each access showed up as main-thread cost while the chat re-renders.
    private var cachedProviders: [any LLMProvider] = []
    private var cachedProvidersKey: String?

    var availableProviders: [any LLMProvider] {
        let key = "\(customBaseURL)|\(customModel)"
        if cachedProvidersKey == key, !cachedProviders.isEmpty {
            return cachedProviders
        }
        let built = Self.buildProviders(customBaseURL: customBaseURL, customModel: customModel)
        cachedProvidersKey = key
        cachedProviders = built
        return built
    }

    /// Providers that can be configured through the shared API-key flow.
    ///
    /// The connect sheet, onboarding, and provider settings all use this
    /// projection instead of maintaining separate provider lists. Custom
    /// OpenAI-compatible endpoints have additional URL configuration and stay
    /// in ProviderManagementView.
    var connectableProviders: [any LLMProvider] {
        availableProviders.filter {
            Self.requiresAPIKey($0.id) && $0.id != ProviderID.custom
        }
    }

    private static func buildProviders(customBaseURL: String, customModel: String) -> [any LLMProvider] {
        var list: [any LLMProvider] = [
            AnthropicProvider(),
            OpenAICompatibleProvider.openAI,
            OpenAICompatibleProvider.deepseek,
            OpenAICompatibleProvider.grok,
            OpenAICompatibleProvider.mistral,
            OpenAICompatibleProvider.openRouter,
            OpenAICompatibleProvider.longCat,
            OpenAICompatibleProvider.groq,
            OpenAICompatibleProvider.opencode,
            OpenAICompatibleProvider.qwenCode,
            OpenAICompatibleProvider.kimiCode,
            GeminiProvider(),
        ]
        if let url = URL(string: customBaseURL), !customBaseURL.isEmpty {
            list.append(OpenAICompatibleProvider.custom(
                baseURL: url,
                model: customModel.isEmpty ? "gpt-4o-mini" : customModel
            ))
        }
        #if APPLE_FM
        if #available(iOS 27, *) {
            list.append(AppleOnDeviceProvider())
            #if APPLE_PCC_SDK
            list.append(AppleAutoProvider())
            list.append(ApplePrivateCloudProvider())
            #elseif IOS27_PCC_EXPERIMENTAL
            list.append(UnavailablePrivateCloudComputeProvider(
                reasonMessage: "Private Cloud Compute requires an Xcode 27 / APPLE_PCC_SDK build."
            ))
            #endif
        }
        #endif
        return list
    }

    var activeProvider: any LLMProvider {
        availableProviders.first { $0.id == activeProviderID } ?? AnthropicProvider()
    }

    var selectedModel: String {
        let models = availableModels(for: activeProvider)
        if !activeModelID.isEmpty, models.contains(activeModelID) { return activeModelID }
        return activeProvider.defaultModel
    }

    static func requiresAPIKey(_ providerID: String) -> Bool {
        !providerID.hasPrefix("apple")
    }

    func isProviderReady(_ providerID: String) -> Bool {
        if !Self.requiresAPIKey(providerID) { return true }
        return connectedProviderIDs.contains(providerID)
    }

    /// True when at least one BYOK provider has a Keychain credential.
    var hasAnyConnectedProvider: Bool {
        !connectedProviderIDs.isEmpty
    }

    /// Re-read cached credential presence into `connectedProviderIDs` after Keychain writes.
    func refreshConnectedProviders() {
        let next = Set(
            ProviderID.allKnown.filter {
                Self.requiresAPIKey($0) && ProviderCredentials.isConnected($0)
            }
        )
        if next != connectedProviderIDs {
            connectedProviderIDs = next
        }
    }

    /// Persist a provider API key and refresh connection state for observers.
    @discardableResult
    func setProviderAPIKey(_ value: String?, for providerID: String) -> Bool {
        let ok = Keychain.set(value, for: Keychain.providerKey(providerID))
        if ok {
            ProviderCredentials.didUpdateKey(for: providerID)
            refreshConnectedProviders()
        }
        return ok
    }

    func availableModels(for provider: any LLMProvider) -> [String] {
        let live = fetchedModels[provider.id] ?? []
        let merged = Array(Set(live + provider.models)).sorted()
        return merged.isEmpty ? provider.models : merged
    }

    func refreshModels(for providerID: String? = nil) async {
        let targets = providerID.map { id in availableProviders.filter { $0.id == id } }
            ?? availableProviders
        for provider in targets {
            guard isProviderReady(provider.id) else { continue }
            if let live = try? await provider.fetchAvailableModels(), !live.isEmpty {
                fetchedModels[provider.id] = live
            }
        }
    }

    func newChat() {
        cancel()
        titleTask?.cancel()
        titleTask = nil
        conversationID = UUID()
        transcript = []
        history = []
        lastError = nil
        lastRoutingDecision = nil
        liveRerouteNotice = nil
        sessionCostUSD = 0
        conversationTitle = ""
        titleSummarized = false
        state = .idle
    }

    func load(_ conversation: SavedConversation) {
        cancel()
        titleTask?.cancel()
        titleTask = nil
        conversationID = conversation.id
        transcript = conversation.transcript
        history = conversation.history
        lastError = nil
        lastRoutingDecision = nil
        liveRerouteNotice = nil
        sessionCostUSD = 0
        conversationTitle = conversation.title
        titleSummarized = !conversation.title.isEmpty
        state = .idle
        if let pid = conversation.providerID,
           availableProviders.contains(where: { $0.id == pid }) {
            smartRoutingEnabled = false
            activeProviderID = pid
            if let mid = conversation.modelID {
                activeModelID = mid
            }
        }
    }

    func saveCurrentConversation() {
        guard !transcript.isEmpty else { return }
        if conversationTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let seed = transcript.first(where: { $0.role == .user })?.text
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            conversationTitle = ConversationTitle.make(from: seed)
        }
        let clipped = ConversationTitle.make(from: conversationTitle)

        var safeTranscript = transcript
        for i in safeTranscript.indices {
            safeTranscript[i].text = SecretRedactor.redact(safeTranscript[i].text)
            for j in safeTranscript[i].toolEvents.indices {
                safeTranscript[i].toolEvents[j].summary =
                    SecretRedactor.redact(safeTranscript[i].toolEvents[j].summary)
            }
        }
        var safeHistory = history
        for i in safeHistory.indices {
            if let content = safeHistory[i].content {
                safeHistory[i].content = SecretRedactor.redact(content)
            }
        }

        let pid = lastRoutingDecision?.providerID ?? activeProviderID
        let mid = lastRoutingDecision?.modelID ?? selectedModel
        let existing = ConversationStore.shared.conversation(id: conversationID)
        let saved = SavedConversation(
            id: conversationID,
            title: SecretRedactor.redact(clipped.isEmpty ? ConversationTitle.emptyPlaceholder : clipped),
            date: Date(),
            transcript: safeTranscript,
            history: safeHistory,
            providerID: pid,
            modelID: mid,
            isPinned: existing?.isPinned ?? false,
            pinnedAt: existing?.pinnedAt,
            isArchived: existing?.isArchived ?? false
        )
        _ = ConversationStore.shared.save(saved)
    }

    func cancel() {
        runGeneration += 1
        runTask?.cancel()
        runTask = nil
        titleTask?.cancel()
        titleTask = nil
        if state.isActive { state = .cancelled }
        endBackgroundTask()
    }

    /// Rate an assistant response and persist it with the conversation.
    func setFeedback(_ feedback: ResponseFeedback?, for messageID: UUID) {
        guard let idx = transcript.firstIndex(where: { $0.id == messageID && $0.role == .assistant }) else { return }
        transcript[idx].feedback = feedback
        saveCurrentConversation()
    }

    /// Delete a message (and later turns when deleting a mid-thread user/assistant pair).
    func deleteMessage(id: UUID) {
        guard !isRunning else { return }
        guard let idx = transcript.firstIndex(where: { $0.id == id }) else { return }
        transcript.removeSubrange(idx...)
        resyncHistoryFromTranscript()
        if transcript.isEmpty {
            ConversationStore.shared.delete(conversationID)
            newChat()
        } else {
            saveCurrentConversation()
        }
    }

    /// Re-run from the user turn preceding this assistant message.
    func regenerate(assistantID: UUID) {
        guard !isRunning else { return }
        guard let aIdx = transcript.firstIndex(where: { $0.id == assistantID && $0.role == .assistant }) else { return }
        guard transcript[..<aIdx].contains(where: { $0.role == .user }) else { return }

        if smartRoutingEnabled || lastRoutingDecision != nil {
            RoutingObservationStore.shared.recordRegenerateAfterSmart()
        }

        transcript.removeSubrange(aIdx...)
        resyncHistoryFromTranscript()
        lastError = nil

        let generation = runGeneration + 1
        runGeneration = generation
        state = .preparing
        runTask = Task { [weak self] in
            await self?.runLoop(generation: generation)
        }
    }

    /// Fork the conversation up to and including `messageID` into a new chat.
    func branch(from messageID: UUID) {
        guard let idx = transcript.firstIndex(where: { $0.id == messageID }) else { return }
        saveCurrentConversation()
        let clipped = Array(transcript.prefix(through: idx))
        let titleSeed = clipped.first(where: { $0.role == .user })?.text ?? conversationTitle
        newChat()
        transcript = clipped
        resyncHistoryFromTranscript()
        conversationTitle = ConversationTitle.make(from: titleSeed)
        saveCurrentConversation()
    }

    /// Rebuild provider history from the UI transcript (best-effort; tool call IDs are not restored).
    private func resyncHistoryFromTranscript() {
        let toolCapable = toolsEnabled
            && (smartRoutingEnabled || activeProvider.capabilities(for: selectedModel).supportsTools)
        history = []
        ensureSystemPrompt(toolsEnabled: toolCapable)
        for msg in transcript {
            switch msg.role {
            case .user:
                let images = msg.attachments.filter(\.isImage).map {
                    LLMImage(mimeType: $0.mimeType, base64: $0.data.base64EncodedString())
                }
                var prompt = msg.text
                for att in msg.attachments where !att.isImage {
                    if let text = String(data: att.data, encoding: .utf8) {
                        let clipped = String(text.prefix(32_000))
                        prompt += "\n\n--- Attached file: \(att.filename) ---\n\(clipped)\n---"
                    }
                }
                history.append(.user(prompt.isEmpty ? "(attachment)" : prompt, images: images))
            case .assistant:
                history.append(.assistant(msg.text.isEmpty ? nil : msg.text))
            case .system, .tool:
                break
            }
        }
    }

    private func beginBackgroundTask() {
        guard backgroundTask == .invalid else { return }
        backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "ApiChatLiteAgentRun") { [weak self] in
            Task { @MainActor in self?.endBackgroundTask() }
        }
    }

    private func endBackgroundTask() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }

    func send(_ text: String, attachments: [Attachment] = []) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty || !attachments.isEmpty else { return }
        guard !isRunning else { return }
        guard attachments.count <= AttachmentSecurity.maxCount else {
            lastError = "Too many attachments (max \(AttachmentSecurity.maxCount))."
            return
        }
        guard attachments.reduce(0, { $0 + $1.data.count }) <= AttachmentSecurity.maxTotalBytes else {
            lastError = "Attachments are too large in total (max 32 MB)."
            return
        }

        for att in attachments {
            if att.data.count > Self.maxAttachmentBytes {
                lastError = "Attachment '\(att.filename)' is too large (max 12 MB)."
                return
            }
            if !AttachmentSecurity.isAllowedMIME(att.mimeType, filename: att.filename) {
                lastError = "Attachment type not allowed: \(att.filename)"
                return
            }
        }

        lastError = nil
        if !didRequestNotificationAuth {
            NotificationManager.requestAuthorizationIfNeeded()
            didRequestNotificationAuth = true
        }
        let images = attachments.filter(\.isImage).map {
            LLMImage(mimeType: $0.mimeType, base64: $0.data.base64EncodedString())
        }

        var prompt = trimmed
        for att in attachments where !att.isImage {
            if let text = String(data: att.data, encoding: .utf8) {
                let clipped = String(text.prefix(32_000))
                prompt += "\n\n--- Attached file: \(att.filename) ---\n\(clipped)\n---"
            } else {
                prompt += "\n\n[Binary attachment \(att.filename) (\(att.data.count) bytes) — not inlined]"
            }
        }

        let userMsg = ChatMessage(role: .user, text: trimmed, attachments: attachments)
        transcript.append(userMsg)
        history.append(.user(prompt.isEmpty ? "(attachment)" : prompt, images: images))
        if conversationTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            conversationTitle = ConversationTitle.make(from: trimmed)
        }

        let generation = runGeneration + 1
        runGeneration = generation
        state = .preparing

        runTask = Task { [weak self] in
            await self?.runLoop(generation: generation)
        }
    }

    private func runLoop(generation: Int) async {
        defer {
            if generation == runGeneration {
                if state.isActive { state = .completed }
                saveCurrentConversation()
                if state == .completed {
                    scheduleTitleSummarization(for: conversationID)
                }
                runTask = nil
                endBackgroundTask()
                notifyIfBackgrounded()
            }
        }

        var provider = activeProvider
        var model = selectedModel

        liveRerouteNotice = nil
        var fallbackQueue: [RoutingFallback] = []
        CandidateCatalogBuilder.bootstrapFromBundledIfNeeded()

        if smartRoutingEnabled {
            if let decision = routeWithEngine() {
                lastRoutingDecision = decision
                fallbackQueue = decision.fallbacks
                if let routedProvider = availableProviders.first(where: { $0.id == decision.providerID }) {
                    provider = routedProvider
                    let models = availableModels(for: routedProvider)
                    model = models.contains(decision.modelID) ? decision.modelID : routedProvider.defaultModel
                }
                RoutingObservationStore.shared.recordMode(decision.mode)
                let connectedIDs = Set(
                    availableProviders.map(\.id).filter { isProviderReady($0) && isProviderAllowed($0) }
                )
                RoutingObservationStore.shared.recordDecisionStability(
                    mode: decision.mode,
                    task: decision.primaryTask,
                    requiredCapabilities: decision.requiredCapabilities,
                    connectedProviderIDs: connectedIDs,
                    winnerProviderID: decision.providerID,
                    winnerModelID: decision.modelID
                )
                if let plan = decision.contextPlan {
                    RoutingObservationStore.shared.recordContextPlan(plan.strategy)
                    routedHistory = contextPlanner.apply(plan: plan, to: history)
                } else {
                    routedHistory = history
                }
            } else {
                state = .failed
                lastError = RoutingEngine().failureExplanation(for: makeRoutingInput())
                return
            }
        } else {
            lastRoutingDecision = nil
            routedHistory = history
            #if DEBUG
            if ShadowRoutingStore.shared.enabled,
               let shadow = RoutingEngine().route(makeRoutingInput(), history: history) {
                ShadowRoutingStore.shared.record(
                    manualProvider: provider.id,
                    manualModel: model,
                    decision: shadow
                )
            }
            #endif
        }

        let toolCapable = toolsEnabled
            && (smartRoutingEnabled || provider.capabilities(for: model).supportsTools)
        ensureSystemPrompt(toolsEnabled: toolCapable, providerID: provider.id, modelID: model)

        guard isProviderReady(provider.id) else {
            state = .failed
            lastError = "No API key for \(provider.displayName). Connect a provider to continue — Bell Link won’t send without credentials."
            return
        }

        var assistantMessage = ChatMessage(role: .assistant, text: "")
        transcript.append(assistantMessage)
        let messageIndex = transcript.count - 1
        var deliveredMeaningfulOutput = false

        do {
            for _ in 0..<Self.maxToolRounds {
                if Task.isCancelled || generation != runGeneration { throw CancellationError() }
                if spendCapUSD > 0 && sessionCostUSD >= spendCapUSD {
                    throw CapReachedError()
                }

                currentPartialText = ""
                lastTranscriptStreamPublish = .distantPast
                lastPublishedStreamUTF8Count = -1
                state = .requestingModel

                let caps = provider.capabilities(for: model)
                let tools: [ToolSpec] = (toolsEnabled && caps.supportsTools) ? enabledToolSpecs : []

                let response: LLMResponse
                do {
                    response = try await streamComplete(
                        provider: provider,
                        model: model,
                        tools: tools,
                        messageIndex: messageIndex,
                        generation: generation
                    )
                } catch {
                    // Live Reroute: only before meaningful output and before tools ran.
                    let streamed = currentPartialText.trimmingCharacters(in: .whitespacesAndNewlines).count
                    if !deliveredMeaningfulOutput,
                       streamed < 24,
                       !streamHasMeaningfulContent,
                       assistantMessage.toolEvents.isEmpty,
                       LiveReroutePolicy.shouldReroute(error: error),
                       let next = fallbackQueue.first,
                       let nextProvider = availableProviders.first(where: { $0.id == next.providerID }),
                       isProviderReady(next.providerID) {
                        fallbackQueue.removeFirst()
                        provider = nextProvider
                        let models = availableModels(for: nextProvider)
                        model = models.contains(next.modelID) ? next.modelID : nextProvider.defaultModel
                        liveRerouteNotice = "The original provider did not begin responding in time. Smart Route continued with \(ModelDisplayName.friendly(model))."
                        ReliabilityStore.shared.recordReroute(from: lastRoutingDecision?.providerID ?? "", to: next.providerID)
                        RoutingObservationStore.shared.recordRerouteAttempt()
                        RoutingObservationStore.shared.recordRerouteSuccess()
                        lastRoutingDecision = lastRoutingDecision.map { prior in
                            RoutingDecision(
                                requestID: prior.requestID,
                                providerID: next.providerID,
                                modelID: model,
                                endpointID: next.providerID == "custom" ? "custom" : nil,
                                responseStrategy: prior.responseStrategy,
                                primaryTask: prior.primaryTask,
                                requiredCapabilities: prior.requiredCapabilities,
                                mode: prior.mode,
                                estimatedCost: prior.estimatedCost,
                                expectedLatency: prior.expectedLatency,
                                fallbacks: Array(fallbackQueue),
                                confidence: prior.confidence,
                                explanation: RoutingExplanation(
                                    summary: "Live Reroute to \(ModelDisplayName.friendly(model)) after the original provider stalled.",
                                    bullets: prior.explanation.bullets + ["Live Reroute recovered before visible output"],
                                    timeline: prior.explanation.timeline + [
                                        RouteTimelineStep(title: "Live Reroute", detail: "\(next.providerID) · \(model)")
                                    ]
                                ),
                                candidateSummaries: prior.candidateSummaries,
                                contextPlan: prior.contextPlan,
                                preferenceInfluence: prior.preferenceInfluence,
                                policyVersion: prior.policyVersion,
                                catalogVersion: prior.catalogVersion,
                                createdAt: Date()
                            )
                        }
                        ensureSystemPrompt(
                            toolsEnabled: toolsEnabled && nextProvider.capabilities(for: model).supportsTools,
                            providerID: provider.id,
                            modelID: model
                        )
                        continue
                    }
                    throw error
                }

                if Task.isCancelled || generation != runGeneration { throw CancellationError() }

                if let usage = response.usage {
                    recordTokenUsage(providerID: provider.id, prompt: usage.promptTokens, completion: usage.completionTokens)
                    sessionCostUSD += costUSD(providerID: provider.id, prompt: usage.promptTokens, completion: usage.completionTokens)
                }

                history.append(.assistant(
                    response.content,
                    calls: response.toolCalls.isEmpty ? nil : response.toolCalls,
                    thoughtSignature: response.thoughtSignature
                ))

                if let content = response.content, !content.isEmpty {
                    assistantMessage.text = content
                    transcript[messageIndex] = assistantMessage
                    if content.trimmingCharacters(in: .whitespacesAndNewlines).count >= 24 {
                        deliveredMeaningfulOutput = true
                    }
                }

                if response.toolCalls.isEmpty {
                    state = .completed
                    return
                }

                state = .executingTool
                for call in response.toolCalls {
                    if Task.isCancelled || generation != runGeneration { throw CancellationError() }
                    let eventIndex = assistantMessage.toolEvents.count
                    let event = ToolEvent(name: call.name, summary: Self.toolSummary(call), status: .running)
                    assistantMessage.toolEvents.append(event)
                    transcript[messageIndex] = assistantMessage

                    let result = await executeTool(call)
                    assistantMessage.toolEvents[eventIndex].status = result.ok ? .success : .failure
                    assistantMessage.toolEvents[eventIndex].summary = result.summary
                    transcript[messageIndex] = assistantMessage
                    history.append(.tool(result.payload, id: call.id, name: call.name))
                }
            }

            assistantMessage.text += "\n\n⚠️ Reached the tool-step limit. Send “continue” to keep going."
            transcript[messageIndex] = assistantMessage
            state = .completed
        } catch is CancellationError {
            if generation == runGeneration { state = .cancelled }
        } catch is CapReachedError {
            let capStr = String(format: "$%.2f", spendCapUSD)
            state = .failed
            lastError = "Spend cap reached (\(capStr)). Raise it in Settings › API Usage & Costs."
            if assistantMessage.text.isEmpty {
                assistantMessage.text = "💸 Stopped at your \(capStr) session spend cap."
                transcript[messageIndex] = assistantMessage
            }
        } catch {
            state = .failed
            lastError = error.localizedDescription
            if assistantMessage.text.isEmpty {
                assistantMessage.text = "Something went wrong: \(error.localizedDescription)"
                transcript[messageIndex] = assistantMessage
            }
        }
    }

    private struct CapReachedError: Error {}

    private func scheduleTitleSummarization(for id: UUID) {
        guard !titleSummarized else { return }
        titleTask?.cancel()
        titleTask = Task { [weak self] in
            await self?.summarizeConversationTitle(expectedID: id)
        }
    }

    private func summarizeConversationTitle(expectedID: UUID) async {
        guard expectedID == conversationID, !titleSummarized else { return }
        guard isProviderReady(activeProviderID) else { return }

        let userText = transcript.first(where: { $0.role == .user })?.text
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let assistantText = transcript.last(where: { $0.role == .assistant })?.text
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !userText.isEmpty, !assistantText.isEmpty else { return }

        let provider = activeProvider
        let model = selectedModel
        let snippetUser = String(userText.prefix(280))
        let snippetAssistant = String(assistantText.prefix(280))
        let messages: [LLMMessage] = [
            .system("""
            Create a short conversation title for a chat history list.
            Rules: 3 to 6 words, Title Case when natural, no quotation marks, no trailing punctuation, no emojis.
            Reply with the title only.
            """),
            .user("User: \(snippetUser)\nAssistant: \(snippetAssistant)")
        ]

        do {
            let response = try await provider.complete(messages: messages, tools: [], model: model)
            guard expectedID == conversationID else { return }
            let cleaned = ConversationTitle.sanitizeLLMTitle(response.content ?? "")
            guard !cleaned.isEmpty else { return }
            conversationTitle = cleaned
            titleSummarized = true
            saveCurrentConversation()
        } catch {
            // Keep the provisional title; summarization is best-effort.
        }
    }

    private func notifyIfBackgrounded() {
        guard !isAppActive else { return }
        let body: String
        switch state {
        case .completed:
            body = "Your chat finished. Open Bell Link to see the reply."
        case .failed:
            body = lastError.map { "Chat stopped: \($0)" } ?? "Your chat run failed."
        case .cancelled:
            body = "Connection paused — the app moved to the background."
        default:
            body = "Your chat finished. Open Bell Link to see the result."
        }
        NotificationManager.notify(title: "Bell Link", body: body)
    }

    /// Cancels any in-flight provider stream when the app backgrounds.
    private func disconnectForBackground() {
        guard isRunning else { return }
        cancel()
        NotificationManager.notify(
            title: "Bell Link",
            body: "Model connection disconnected because the app moved to the background."
        )
    }

    // MARK: - Token Tracking & Costs

    func recordTokenUsage(providerID: String, prompt: Int, completion: Int) {
        let pKey = "tokens_prompt_\(providerID)"
        let cKey = "tokens_completion_\(providerID)"
        let defaults = UserDefaults.standard
        defaults.set(defaults.integer(forKey: pKey) + prompt, forKey: pKey)
        defaults.set(defaults.integer(forKey: cKey) + completion, forKey: cKey)
    }

    func promptTokens(for providerID: String) -> Int {
        UserDefaults.standard.integer(forKey: "tokens_prompt_\(providerID)")
    }

    func completionTokens(for providerID: String) -> Int {
        UserDefaults.standard.integer(forKey: "tokens_completion_\(providerID)")
    }

    func estimatedCost(for providerID: String) -> Double {
        costUSD(providerID: providerID,
                prompt: promptTokens(for: providerID),
                completion: completionTokens(for: providerID))
    }

    /// USD estimate for a token delta (ballpark 2026 pricing). Free/local = 0.
    func costUSD(providerID: String, prompt: Int, completion: Int) -> Double {
        let p = Double(prompt), c = Double(completion)
        switch providerID {
        case "anthropic": return (p * 3.0 / 1_000_000.0) + (c * 15.0 / 1_000_000.0)
        case "openai":    return (p * 2.50 / 1_000_000.0) + (c * 15.0 / 1_000_000.0)
        case "deepseek":  return (p * 0.14 / 1_000_000.0) + (c * 0.28 / 1_000_000.0)
        case "grok":      return (p * 2.0 / 1_000_000.0) + (c * 6.0 / 1_000_000.0)
        case "mistral":   return (p * 2.0 / 1_000_000.0) + (c * 6.0 / 1_000_000.0)
        case "gemini":    return (p * 0.15 / 1_000_000.0) + (c * 0.60 / 1_000_000.0)
        case "openrouter": return (p * 0.15 / 1_000_000.0) + (c * 0.60 / 1_000_000.0)
        case "longcat":   return (p * 0.75 / 1_000_000.0) + (c * 2.95 / 1_000_000.0)
        case "groq":      return (p * 0.59 / 1_000_000.0) + (c * 0.79 / 1_000_000.0)
        case "opencode":  return (p * 0.14 / 1_000_000.0) + (c * 0.28 / 1_000_000.0)
        case "custom", "qwen-code", "kimi-code":
            return (p * 0.50 / 1_000_000.0) + (c * 1.50 / 1_000_000.0)
        default:          return 0.0
        }
    }

    func resetTokenStats() {
        for pid in ["anthropic", "openai", "deepseek", "grok", "mistral", "gemini",
                    "custom", "openrouter", "longcat", "groq", "opencode", "qwen-code", "kimi-code"] {
            UserDefaults.standard.removeObject(forKey: "tokens_prompt_\(pid)")
            UserDefaults.standard.removeObject(forKey: "tokens_completion_\(pid)")
        }
        objectWillChange.send()
    }

    private func streamComplete(
        provider: any LLMProvider,
        model: String,
        tools: [ToolSpec],
        messageIndex: Int,
        generation: Int
    ) async throws -> LLMResponse {
        state = .receivingModel
        streamHasMeaningfulContent = false
        await ttftGate.reset()
        let messages = routedHistory.isEmpty ? history : routedHistory
        let learnedThreshold = await TTFTMetricsStore.shared.threshold(providerID: provider.id, modelID: model)
        let threshold = min(90, max(30, learnedThreshold))
        let gate = ttftGate

        return try await withThrowingTaskGroup(of: LLMResponse.self) { group in
            group.addTask {
                try await provider.stream(
                    messages: messages,
                    tools: tools,
                    model: model,
                    onActivity: { activity in
                        Task { @MainActor in
                            guard generation == self.runGeneration else { return }
                            switch activity {
                            case .connected, .reasoning:
                                if self.state != .receivingModel { self.state = .receivingModel }
                            case .toolCall:
                                if self.state != .executingTool { self.state = .requestingModel }
                            }
                        }
                        Task { await gate.markProgress() }
                    },
                    onText: { partial in
                        Task {
                            await gate.observeText(partial)
                            let meaningful = await gate.hasMeaningfulContent
                            await MainActor.run {
                                guard generation == self.runGeneration else { return }
                                if meaningful { self.streamHasMeaningfulContent = true }
                                self.publishStreamingText(partial, at: messageIndex)
                            }
                        }
                    }
                )
            }
            group.addTask {
                // Use a sliding stall clock. A connected stream that is
                // emitting reasoning/tool deltas gets more time, while a
                // genuinely silent request still reroutes instead of hanging
                // until URLSession's much longer transport timeout.
                let hardDeadline = Date().addingTimeInterval(120)
                var stallDeadline = Date().addingTimeInterval(threshold)
                var observedProgressAt = await gate.lastProgressAt
                while Date() < hardDeadline {
                    try await Task.sleep(nanoseconds: 200_000_000)
                    try Task.checkCancellation()
                    if await gate.hasMeaningfulContent {
                        // First tokens arrived; park until the stream task wins and cancelAll runs.
                        while !Task.isCancelled {
                            try await Task.sleep(nanoseconds: 500_000_000)
                        }
                        throw CancellationError()
                    }
                    let progressAt = await gate.lastProgressAt
                    if progressAt > observedProgressAt {
                        observedProgressAt = progressAt
                        stallDeadline = min(hardDeadline, Date().addingTimeInterval(threshold))
                    }
                    if Date() >= stallDeadline { break }
                }
                if await gate.hasMeaningfulContent {
                    throw CancellationError()
                }
                throw TTFTTimeoutError(threshold: threshold, providerID: provider.id, modelID: model)
            }

            do {
                guard let first = try await group.next() else {
                    throw CancellationError()
                }
                group.cancelAll()
                if let ttft = await gate.ttftIfAvailable() {
                    await TTFTMetricsStore.shared.record(providerID: provider.id, modelID: model, ttft: ttft)
                }
                return first
            } catch {
                group.cancelAll()
                throw error
            }
        }
    }

    private func publishStreamingText(_ partial: String, at messageIndex: Int) {
        guard messageIndex < transcript.count else { return }
        currentPartialText = partial
        let now = Date()
        let count = partial.utf8.count
        guard now.timeIntervalSince(lastTranscriptStreamPublish) >= Self.streamPublishMinInterval,
              lastPublishedStreamUTF8Count != count else { return }
        lastTranscriptStreamPublish = now
        lastPublishedStreamUTF8Count = count
        transcript[messageIndex].text = partial
    }

    private func makeRoutingInput() -> RoutingInput {
        let lastUser = history.last(where: { $0.role == "user" })
        let prompt = lastUser?.content ?? ""
        let connectedIDs = Set(
            availableProviders
                .map(\.id)
                .filter { isProviderReady($0) && isProviderAllowed($0) }
        )
        let pref = RoutingPreferenceStore.shared.preferredProvider(prompt: prompt)
        let excluded = Set(
            availableProviders.map(\.id).filter { !isProviderAllowed($0) }
        )
        let continuityProvider = lastRoutingDecision?.providerID
        let continuityModel = lastRoutingDecision?.modelID
        return RoutingInput(
            prompt: prompt,
            hasImages: !(lastUser?.images?.isEmpty ?? true),
            toolsEnabled: !enabledToolNames.isEmpty,
            connectedProviderIDs: connectedIDs,
            customEndpointConfigured: !customBaseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && connectedIDs.contains("custom"),
            policy: RoutingPolicy(
                mode: SmartRouteMode.from(strategy: routingStrategy),
                toolsEnabled: !enabledToolNames.isEmpty,
                maxEstimatedCostUSD: spendCapUSD > 0 ? spendCapUSD : nil,
                allowRemoteClassifier: false,
                excludedProviderIDs: excluded,
                preferredProviderID: pref?.providerID,
                preferenceExplanation: pref?.explanation
            ),
            currentProviderID: continuityProvider,
            currentModelID: continuityModel
        )
    }

    private func routeWithEngine() -> RoutingDecision? {
        let input = makeRoutingInput()
        let promptTokens = max(input.prompt.count / 4, 80)
        let decision = RoutingEngine().route(input, history: history) { [weak self] pid in
            self?.costUSD(providerID: pid, prompt: promptTokens, completion: 400) ?? 0
        }
        if decision != nil {
            ReliabilityStore.shared.recordAutoRoute()
        }
        return decision
    }

    private var allowList: Set<String> {
        let parts = allowListRaw.split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces) }
        return Set(parts.filter { !$0.isEmpty })
    }

    func isProviderAllowed(_ id: String) -> Bool {
        allowList.isEmpty || allowList.contains(id)
    }

    func setProviderAllowed(_ id: String, allowed: Bool) {
        var set = allowList
        if allowList.isEmpty {
            set = Set(availableProviders.map(\.id))
        }
        if allowed { set.insert(id) } else { set.remove(id) }
        allowListRaw = set.sorted().joined(separator: ",")
    }

    static let tools: [ToolSpec] = [
        ToolSpec(
            name: "get_current_time",
            description: "Returns the current date and time in ISO-8601, plus the device timezone.",
            parameters: [
                "type": "object",
                "properties": [
                    "timezone": [
                        "type": "string",
                        "description": "Optional IANA timezone (e.g. Europe/Istanbul). Defaults to device timezone."
                    ]
                ]
            ]
        ),
        ToolSpec(
            name: "calculate",
            description: "Evaluate a basic arithmetic expression (+ - * / parentheses, decimals).",
            parameters: [
                "type": "object",
                "properties": [
                    "expression": [
                        "type": "string",
                        "description": "Math expression to evaluate, e.g. (12.5 + 3) * 2"
                    ]
                ],
                "required": ["expression"]
            ]
        ),
        ToolSpec(
            name: "web_search",
            description: "Search the public web via DuckDuckGo Instant Answer and return a short summary plus related topics.",
            parameters: [
                "type": "object",
                "properties": [
                    "query": [
                        "type": "string",
                        "description": "Search query"
                    ]
                ],
                "required": ["query"]
            ]
        ),
        ToolSpec(
            name: "fetch_url",
            description: "Fetch a URL and return truncated plain text (max ~8 KB). Use for reading public pages.",
            parameters: [
                "type": "object",
                "properties": [
                    "url": [
                        "type": "string",
                        "description": "https URL to fetch"
                    ]
                ],
                "required": ["url"]
            ]
        ),
    ]

    var enabledToolNames: Set<String> {
        guard toolsEnabled else { return [] }
        var names: Set<String> = []
        if currentTimeToolEnabled { names.insert("get_current_time") }
        if calculatorToolEnabled { names.insert("calculate") }
        if webSearchToolEnabled { names.insert("web_search") }
        if urlReaderToolEnabled { names.insert("fetch_url") }
        return names
    }

    private var enabledToolSpecs: [ToolSpec] {
        let names = enabledToolNames
        return Self.tools.filter { names.contains($0.name) }
    }

    private struct ToolResult {
        var ok: Bool
        var summary: String
        var payload: String
    }

    private static func toolSummary(_ call: LLMToolCall) -> String {
        let args = (try? JSONSerialization.jsonObject(with: Data(call.argumentsJSON.utf8))) as? [String: Any]
        switch call.name {
        case "get_current_time": return "Current time"
        case "calculate": return "Calc: \(args?["expression"] as? String ?? "…")"
        case "web_search": return "Search: \(args?["query"] as? String ?? "…")"
        case "fetch_url": return "Fetch: \(args?["url"] as? String ?? "…")"
        default: return call.name
        }
    }

    private func executeTool(_ call: LLMToolCall) async -> ToolResult {
        guard enabledToolNames.contains(call.name) else {
            return ToolResult(
                ok: false,
                summary: "Tool disabled",
                payload: "{\"error\":\"This tool is disabled in Settings.\"}"
            )
        }
        let args = (try? JSONSerialization.jsonObject(with: Data(call.argumentsJSON.utf8))) as? [String: Any] ?? [:]
        switch call.name {
        case "get_current_time": return Self.toolGetCurrentTime(args)
        case "calculate": return Self.toolCalculate(args)
        case "web_search": return await Self.toolWebSearch(args)
        case "fetch_url": return await Self.toolFetchURL(args)
        default:
            return ToolResult(ok: false, summary: "Unknown tool", payload: "{\"error\":\"Unknown tool \(call.name)\"}")
        }
    }

    private static func toolGetCurrentTime(_ args: [String: Any]) -> ToolResult {
        let tzName = args["timezone"] as? String
        let tz = tzName.flatMap { TimeZone(identifier: $0) } ?? .current
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = tz
        let iso = formatter.string(from: Date())
        return ToolResult(ok: true, summary: iso, payload: "{\"iso\":\"\(iso)\",\"timezone\":\"\(tz.identifier)\"}")
    }

    private static func toolCalculate(_ args: [String: Any]) -> ToolResult {
        let expression = (args["expression"] as? String ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !expression.isEmpty else {
            return ToolResult(ok: false, summary: "Empty expression", payload: "{\"error\":\"empty expression\"}")
        }
        let allowed = CharacterSet(charactersIn: "0123456789.+-*/() ")
        guard expression.unicodeScalars.allSatisfy({ allowed.contains($0) }) else {
            return ToolResult(ok: false, summary: "Invalid chars", payload: "{\"error\":\"only basic arithmetic is allowed\"}")
        }
        guard let result = evaluateArithmetic(expression) else {
            return ToolResult(ok: false, summary: "Could not evaluate", payload: "{\"error\":\"evaluation failed\"}")
        }
        let text = String(format: "%g", result)
        let dict: [String: Any] = ["expression": expression, "result": text]
        let json = (try? JSONSerialization.data(withJSONObject: dict)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
        return ToolResult(ok: true, summary: text, payload: json)
    }

    private static func evaluateArithmetic(_ input: String) -> Double? {
        var s = input.replacingOccurrences(of: " ", with: "")
        guard !s.isEmpty else { return nil }

        func parseExpression() -> Double? {
            guard var value = parseTerm() else { return nil }
            while s.first == "+" || s.first == "-" {
                let op = s.removeFirst()
                guard let rhs = parseTerm() else { return nil }
                value = op == "+" ? value + rhs : value - rhs
            }
            return value
        }

        func parseTerm() -> Double? {
            guard var value = parseFactor() else { return nil }
            while s.first == "*" || s.first == "/" {
                let op = s.removeFirst()
                guard let rhs = parseFactor() else { return nil }
                if op == "/" {
                    guard rhs != 0 else { return nil }
                    value /= rhs
                } else {
                    value *= rhs
                }
            }
            return value
        }

        func parseFactor() -> Double? {
            if s.first == "+" { s.removeFirst(); return parseFactor() }
            if s.first == "-" {
                s.removeFirst()
                guard let v = parseFactor() else { return nil }
                return -v
            }
            if s.first == "(" {
                s.removeFirst()
                guard let v = parseExpression() else { return nil }
                guard s.first == ")" else { return nil }
                s.removeFirst()
                return v
            }
            var number = ""
            while let c = s.first, c.isNumber || c == "." {
                number.append(s.removeFirst())
            }
            return Double(number)
        }

        let value = parseExpression()
        return s.isEmpty ? value : nil
    }

    private static func toolWebSearch(_ args: [String: Any]) async -> ToolResult {
        let query = (args["query"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            return ToolResult(ok: false, summary: "Empty query", payload: "{\"error\":\"empty query\"}")
        }
        var components = URLComponents(string: "https://api.duckduckgo.com/")!
        components.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "no_html", value: "1"),
            URLQueryItem(name: "skip_disambig", value: "1"),
        ]
        guard let url = components.url else {
            return ToolResult(ok: false, summary: "Bad URL", payload: "{\"error\":\"bad url\"}")
        }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return ToolResult(ok: false, summary: "Bad response", payload: "{\"error\":\"decode failed\"}")
            }
            let abstract = obj["AbstractText"] as? String ?? ""
            let heading = obj["Heading"] as? String ?? ""
            let abstractURL = obj["AbstractURL"] as? String ?? ""
            var topics: [String] = []
            if let related = obj["RelatedTopics"] as? [[String: Any]] {
                for item in related.prefix(5) {
                    if let text = item["Text"] as? String { topics.append(text) }
                }
            }
            let summary = abstract.isEmpty
                ? (heading.isEmpty ? "No instant answer" : heading)
                : String(abstract.prefix(120))
            let payload: [String: Any] = [
                "query": query,
                "heading": heading,
                "abstract": abstract,
                "url": abstractURL,
                "related": topics,
            ]
            let json = (try? JSONSerialization.data(withJSONObject: payload))
                .flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
            return ToolResult(ok: true, summary: summary, payload: json)
        } catch {
            return ToolResult(ok: false, summary: "Search failed",
                              payload: "{\"error\":\"\(error.localizedDescription)\"}")
        }
    }

    private static func toolFetchURL(_ args: [String: Any]) async -> ToolResult {
        guard let raw = args["url"] as? String else {
            return ToolResult(ok: false, summary: "Bad URL", payload: "{\"error\":\"url is required\"}")
        }
        do {
            let response = try await PublicURLFetcher.fetch(rawURL: raw)
            var text = String(data: response.data, encoding: .utf8) ?? ""
            if text.contains("<html") || text.contains("<HTML") {
                text = text.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
                text = text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            }
            let clipped = String(text.prefix(8_000))
            let dict: [String: Any] = [
                "status": response.statusCode,
                "url": response.finalURL.absoluteString,
                "text": clipped,
            ]
            let json = (try? JSONSerialization.data(withJSONObject: dict))
                .flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
            return ToolResult(
                ok: (200..<300).contains(response.statusCode),
                summary: "HTTP \(response.statusCode)",
                payload: json
            )
        } catch {
            return ToolResult(ok: false, summary: "Fetch failed",
                              payload: "{\"error\":\"\(error.localizedDescription)\"}")
        }
    }

    /// Rebuilds the leading system message with base prompt + optional per-model memory.
    func ensureSystemPrompt(toolsEnabled: Bool, providerID: String? = nil, modelID: String? = nil) {
        let pid = providerID ?? activeProviderID
        let mid = modelID ?? selectedModel
        let toolNames = toolsEnabled ? enabledToolNames.sorted() : []
        var prompt = Self.systemPrompt(toolNames: toolNames)
        let memory = ModelMemoryStore.shared.memory(providerID: pid, modelID: mid)
        if !memory.isEmpty {
            prompt += """


            ## Persistent memory for this model
            The user asked you to remember the following across chats with this model. Honor it when relevant; do not invent extras.
            \(memory)
            """
        }
        if history.first?.role == "system" {
            history[0] = .system(prompt)
        } else {
            history.insert(.system(prompt), at: 0)
        }
    }

    static func systemPrompt(toolNames: [String]) -> String {
        var prompt = """
        You are Bell Link — a helpful, concise multi-provider chat assistant.
        Prefer clear answers. Use markdown when it helps (lists, code fences).
        Never repeat or echo API keys, tokens, or passwords the user may paste.
        """
        if !toolNames.isEmpty {
            prompt += """


            You have these enabled tools: \(toolNames.joined(separator: ", ")).
            Use tools when they improve accuracy (math, current events, reading a URL).
            Do not invent tool results — call the tool.
            """
        }
        return prompt
    }
}
