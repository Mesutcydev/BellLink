import Foundation

/// On-device learning from manual overrides and explicit rules. Never stores prompt text.
@MainActor
final class RoutingPreferenceStore: ObservableObject {
    static let shared = RoutingPreferenceStore()

    private let countsKey = "routingPreferences.v2"
    private let legacyCountsKey = "routingPreferences.v1"
    private let avoidedKey = "routingPreferences.avoidedModels"
    private let continuityKey = "routingPreferences.keepContinuity"
    private let fastShortKey = "routingPreferences.preferFastShort"
    private let learningEnabledKey = "routingPreferences.learningEnabled"

    /// task rawValue → providerID → count
    @Published private(set) var providerCounts: [String: [String: Int]] = [:]
    @Published private(set) var avoidedModels: Set<String> = []
    @Published var keepContinuityDuringFollowUps: Bool {
        didSet { UserDefaults.standard.set(keepContinuityDuringFollowUps, forKey: continuityKey) }
    }
    @Published var preferFasterForShortQuestions: Bool {
        didSet { UserDefaults.standard.set(preferFasterForShortQuestions, forKey: fastShortKey) }
    }
    @Published var learningEnabled: Bool {
        didSet { UserDefaults.standard.set(learningEnabled, forKey: learningEnabledKey) }
    }

    private init() {
        keepContinuityDuringFollowUps = UserDefaults.standard.object(forKey: continuityKey) as? Bool ?? true
        preferFasterForShortQuestions = UserDefaults.standard.bool(forKey: fastShortKey)
        learningEnabled = UserDefaults.standard.object(forKey: learningEnabledKey) as? Bool ?? true
        reload()
    }

    // MARK: - Sync accessors for routing engine (UserDefaults; no prompt text)

    nonisolated static var continuityPreferred: Bool {
        if UserDefaults.standard.object(forKey: "routingPreferences.keepContinuity") == nil { return true }
        return UserDefaults.standard.bool(forKey: "routingPreferences.keepContinuity")
    }

    nonisolated static var preferFastForShort: Bool {
        UserDefaults.standard.bool(forKey: "routingPreferences.preferFastShort")
    }

    nonisolated static var avoidedModelKeys: Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: "routingPreferences.avoidedModels") ?? [])
    }

    // MARK: - Rules surface

    struct LearnedRule: Identifiable, Equatable {
        let id: String
        let title: String
        let detail: String
        let kind: Kind

        enum Kind: Equatable {
            case providerPreference(task: String, providerID: String)
            case avoidedModel(key: String)
            case continuity
            case fastShort
        }
    }

    var rules: [LearnedRule] {
        var list: [LearnedRule] = []
        if keepContinuityDuringFollowUps {
            list.append(LearnedRule(
                id: "continuity",
                title: "Keep the current model during follow-ups",
                detail: "When the current route still meets hard requirements, Smart Route prefers it.",
                kind: .continuity
            ))
        }
        if preferFasterForShortQuestions {
            list.append(LearnedRule(
                id: "fast-short",
                title: "Prefer faster models for short questions",
                detail: "Short casual prompts get a speed bonus when scoring.",
                kind: .fastShort
            ))
        }
        for key in avoidedModels.sorted() {
            let parts = key.split(separator: "|", maxSplits: 1).map(String.init)
            let provider = parts.first ?? key
            let model = parts.count > 1 ? parts[1] : key
            list.append(LearnedRule(
                id: "avoid-\(key)",
                title: "Avoid \(ModelDisplayName.friendly(model)) automatically",
                detail: "Won’t be chosen by Smart Route unless no alternative remains eligible.",
                kind: .avoidedModel(key: key)
            ))
            _ = provider
        }
        for (task, map) in providerCounts.sorted(by: { $0.key < $1.key }) {
            guard let winner = map.max(by: { $0.value < $1.value }), winner.value >= 2 else { continue }
            let taskLabel = RoutingTask(rawValue: task)?.userLabel.lowercased() ?? task
            list.append(LearnedRule(
                id: "pref-\(task)-\(winner.key)",
                title: "Prefer \(ProviderBrand.friendlyName(forID: winner.key)) for \(taskLabel)",
                detail: "Learned from \(winner.value) manual choices for similar tasks.",
                kind: .providerPreference(task: task, providerID: winner.key)
            ))
        }
        return list
    }

    /// Record that the user chose `providerID` after (or instead of) an Auto route for this prompt.
    func recordOverride(prompt: String, providerID: String) {
        guard learningEnabled else { return }
        let task = RequestAnalyzer().analyze(
            RoutingInput(
                prompt: prompt,
                hasImages: false,
                toolsEnabled: false,
                connectedProviderIDs: [],
                customEndpointConfigured: false,
                policy: RoutingPolicy(
                    mode: .balanced,
                    toolsEnabled: false,
                    maxEstimatedCostUSD: nil,
                    allowRemoteClassifier: false,
                    excludedProviderIDs: [],
                    preferredProviderID: nil,
                    preferenceExplanation: nil
                )
            )
        ).primaryTask
        let bucket = preferenceKey(task: task, prompt: prompt)
        var map = providerCounts[bucket] ?? [:]
        map[providerID, default: 0] += 1
        providerCounts[bucket] = map
        persist()
        RoutingObservationStore.shared.recordPreferenceCreated()
    }

    func preferredProvider(prompt: String) -> (providerID: String, explanation: String)? {
        let task = RequestAnalyzer().analyze(
            RoutingInput(
                prompt: prompt,
                hasImages: false,
                toolsEnabled: false,
                connectedProviderIDs: [],
                customEndpointConfigured: false,
                policy: RoutingPolicy(
                    mode: .balanced,
                    toolsEnabled: false,
                    maxEstimatedCostUSD: nil,
                    allowRemoteClassifier: false,
                    excludedProviderIDs: [],
                    preferredProviderID: nil,
                    preferenceExplanation: nil
                )
            )
        ).primaryTask
        let bucket = preferenceKey(task: task, prompt: prompt)
        guard let map = providerCounts[bucket], let winner = map.max(by: { $0.value < $1.value }) else {
            return nil
        }
        guard winner.value >= 2 else { return nil }
        return (
            winner.key,
            "You usually prefer \(ProviderBrand.friendlyName(forID: winner.key)) for \(task.userLabel.lowercased())"
        )
    }

    func avoidModel(providerID: String, modelID: String) {
        avoidedModels.insert("\(providerID)|\(modelID)")
        persistAvoided()
        RoutingObservationStore.shared.recordPreferenceCreated()
    }

    func removeRule(_ rule: LearnedRule) {
        switch rule.kind {
        case .continuity:
            keepContinuityDuringFollowUps = false
        case .fastShort:
            preferFasterForShortQuestions = false
        case .avoidedModel(let key):
            avoidedModels.remove(key)
            persistAvoided()
        case .providerPreference(let task, let providerID):
            var map = providerCounts[task] ?? [:]
            map.removeValue(forKey: providerID)
            if map.isEmpty { providerCounts.removeValue(forKey: task) }
            else { providerCounts[task] = map }
            persist()
        }
        RoutingObservationStore.shared.recordPreferenceRemoved()
    }

    func resetAll() {
        providerCounts = [:]
        avoidedModels = []
        keepContinuityDuringFollowUps = true
        preferFasterForShortQuestions = false
        persist()
        persistAvoided()
        RoutingObservationStore.shared.recordPreferenceRemoved()
    }

    func reset(providerID: String) {
        for key in providerCounts.keys {
            providerCounts[key]?[providerID] = nil
            if providerCounts[key]?.isEmpty == true {
                providerCounts.removeValue(forKey: key)
            }
        }
        avoidedModels = avoidedModels.filter { !$0.hasPrefix("\(providerID)|") }
        persist()
        persistAvoided()
    }

    func reset(task: RoutingTask) {
        providerCounts.removeValue(forKey: task.rawValue)
        // Also clear specialized buckets like coding|swift
        for key in providerCounts.keys where key.hasPrefix(task.rawValue) {
            providerCounts.removeValue(forKey: key)
        }
        persist()
    }

    private func preferenceKey(task: RoutingTask, prompt: String) -> String {
        let text = prompt.lowercased()
        if text.contains("swift") || text.contains("xcode") || text.contains("ios") {
            return "\(task.rawValue)|swift"
        }
        if text.contains("translate") || text.contains("translation") {
            return "\(task.rawValue)|translate"
        }
        if text.contains("code") || text.contains("debug") || text.contains("compile") {
            return "\(task.rawValue)|code"
        }
        return task.rawValue
    }

    private func persist() {
        UserDefaults.standard.set(providerCounts, forKey: countsKey)
        objectWillChange.send()
    }

    private func persistAvoided() {
        UserDefaults.standard.set(Array(avoidedModels), forKey: avoidedKey)
        objectWillChange.send()
    }

    private func reload() {
        if let v2 = UserDefaults.standard.dictionary(forKey: countsKey) as? [String: [String: Int]] {
            providerCounts = v2
        } else if let v1 = UserDefaults.standard.dictionary(forKey: legacyCountsKey) as? [String: [String: Int]] {
            // Migrate legacy TaskDifficulty buckets into RoutingTask-ish keys.
            var migrated: [String: [String: Int]] = [:]
            for (key, map) in v1 {
                let newKey: String
                switch key.split(separator: "|").first.map(String.init) {
                case "planning": newKey = key.replacingOccurrences(of: "planning", with: RoutingTask.deepReasoning.rawValue)
                case "bulkUpdates": newKey = key.replacingOccurrences(of: "bulkUpdates", with: RoutingTask.coding.rawValue)
                case "quickFix": newKey = key.replacingOccurrences(of: "quickFix", with: RoutingTask.casualChat.rawValue)
                default: newKey = key
                }
                migrated[newKey] = map
            }
            providerCounts = migrated
            persist()
        }
        avoidedModels = Set(UserDefaults.standard.stringArray(forKey: avoidedKey) ?? [])
    }
}
