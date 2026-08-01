import Foundation

/// Content-free local observation for Smart Route post-ship. Never stores prompts or responses.
@MainActor
final class RoutingObservationStore: ObservableObject {
    static let shared = RoutingObservationStore()

    private let defaults = UserDefaults.standard
    private let prefix = "smartRoute.observe.v1."

    @Published private(set) var explainOpenCount: Int
    @Published private(set) var avoidModelCount: Int
    @Published private(set) var preferenceCreateCount: Int
    @Published private(set) var preferenceRemoveCount: Int
    @Published private(set) var regenerateAfterSmartCount: Int
    @Published private(set) var rerouteSuccessCount: Int
    @Published private(set) var rerouteAttemptCount: Int
    @Published private(set) var modeUsage: [String: Int]
    @Published private(set) var contextPlanUsage: [String: Int]
    @Published private(set) var taskOverrideCounts: [String: Int]
    @Published private(set) var unknownCapabilityCount: Int
    @Published private(set) var catalogMismatchCount: Int
    /// Same request class → same winner.
    @Published private(set) var decisionStableCount: Int
    /// Same request class → different winner than last time.
    @Published private(set) var decisionChangedCount: Int
    /// Last winner per content-free request class key.
    private var lastWinnerByClass: [String: String]

    private init() {
        explainOpenCount = defaults.integer(forKey: prefix + "explainOpen")
        avoidModelCount = defaults.integer(forKey: prefix + "avoidModel")
        preferenceCreateCount = defaults.integer(forKey: prefix + "prefCreate")
        preferenceRemoveCount = defaults.integer(forKey: prefix + "prefRemove")
        regenerateAfterSmartCount = defaults.integer(forKey: prefix + "regenSmart")
        rerouteSuccessCount = defaults.integer(forKey: prefix + "rerouteSuccess")
        rerouteAttemptCount = defaults.integer(forKey: prefix + "rerouteAttempt")
        unknownCapabilityCount = defaults.integer(forKey: prefix + "unknownCapability")
        catalogMismatchCount = defaults.integer(forKey: prefix + "catalogMismatch")
        decisionStableCount = defaults.integer(forKey: prefix + "decisionStable")
        decisionChangedCount = defaults.integer(forKey: prefix + "decisionChanged")
        modeUsage = defaults.dictionary(forKey: prefix + "modeUsage") as? [String: Int] ?? [:]
        contextPlanUsage = defaults.dictionary(forKey: prefix + "contextPlan") as? [String: Int] ?? [:]
        taskOverrideCounts = defaults.dictionary(forKey: prefix + "taskOverride") as? [String: Int] ?? [:]
        lastWinnerByClass = defaults.dictionary(forKey: prefix + "lastWinnerByClass") as? [String: String] ?? [:]
    }

    func recordExplainOpen() {
        explainOpenCount += 1
        defaults.set(explainOpenCount, forKey: prefix + "explainOpen")
    }

    func recordAvoidModel() {
        avoidModelCount += 1
        defaults.set(avoidModelCount, forKey: prefix + "avoidModel")
    }

    func recordPreferenceCreated() {
        preferenceCreateCount += 1
        defaults.set(preferenceCreateCount, forKey: prefix + "prefCreate")
    }

    func recordPreferenceRemoved() {
        preferenceRemoveCount += 1
        defaults.set(preferenceRemoveCount, forKey: prefix + "prefRemove")
    }

    func recordRegenerateAfterSmart() {
        regenerateAfterSmartCount += 1
        defaults.set(regenerateAfterSmartCount, forKey: prefix + "regenSmart")
    }

    func recordRerouteAttempt() {
        rerouteAttemptCount += 1
        defaults.set(rerouteAttemptCount, forKey: prefix + "rerouteAttempt")
    }

    func recordRerouteSuccess() {
        rerouteSuccessCount += 1
        defaults.set(rerouteSuccessCount, forKey: prefix + "rerouteSuccess")
    }

    func recordMode(_ mode: SmartRouteMode) {
        modeUsage[mode.rawValue, default: 0] += 1
        defaults.set(modeUsage, forKey: prefix + "modeUsage")
    }

    func recordContextPlan(_ strategy: ContextRoutingStrategy) {
        contextPlanUsage[strategy.rawValue, default: 0] += 1
        defaults.set(contextPlanUsage, forKey: prefix + "contextPlan")
    }

    func recordOverride(task: RoutingTask, mode: SmartRouteMode) {
        let key = "\(task.rawValue)|\(mode.rawValue)"
        taskOverrideCounts[key, default: 0] += 1
        defaults.set(taskOverrideCounts, forKey: prefix + "taskOverride")
    }

    func recordUnknownCapability() {
        unknownCapabilityCount += 1
        defaults.set(unknownCapabilityCount, forKey: prefix + "unknownCapability")
    }

    func recordCatalogMismatch() {
        catalogMismatchCount += 1
        defaults.set(catalogMismatchCount, forKey: prefix + "catalogMismatch")
    }

    /// Decision Stability: same class of request under equivalent conditions → same winner?
    /// Class key uses mode, task, required capabilities, and connected provider set — never prompt text.
    func recordDecisionStability(
        mode: SmartRouteMode,
        task: RoutingTask,
        requiredCapabilities: [RouteCapability],
        connectedProviderIDs: Set<String>,
        winnerProviderID: String,
        winnerModelID: String
    ) {
        let caps = requiredCapabilities.map(\.rawValue).sorted().joined(separator: ",")
        let providers = connectedProviderIDs.sorted().joined(separator: ",")
        let classKey = "\(mode.rawValue)|\(task.rawValue)|\(caps)|\(providers)"
        let winner = "\(winnerProviderID)|\(winnerModelID)"
        if let previous = lastWinnerByClass[classKey] {
            if previous == winner {
                decisionStableCount += 1
                defaults.set(decisionStableCount, forKey: prefix + "decisionStable")
            } else {
                decisionChangedCount += 1
                defaults.set(decisionChangedCount, forKey: prefix + "decisionChanged")
            }
        }
        lastWinnerByClass[classKey] = winner
        defaults.set(lastWinnerByClass, forKey: prefix + "lastWinnerByClass")
    }

    var rerouteSuccessRate: Double? {
        guard rerouteAttemptCount > 0 else { return nil }
        return Double(rerouteSuccessCount) / Double(rerouteAttemptCount)
    }

    /// Share of comparable class re-routes that kept the same winner.
    var decisionStabilityRate: Double? {
        let total = decisionStableCount + decisionChangedCount
        guard total > 0 else { return nil }
        return Double(decisionStableCount) / Double(total)
    }

    func resetAll() {
        let keys = [
            "explainOpen", "avoidModel", "prefCreate", "prefRemove", "regenSmart",
            "rerouteSuccess", "rerouteAttempt", "unknownCapability", "catalogMismatch",
            "modeUsage", "contextPlan", "taskOverride",
            "decisionStable", "decisionChanged", "lastWinnerByClass"
        ]
        for key in keys { defaults.removeObject(forKey: prefix + key) }
        explainOpenCount = 0
        avoidModelCount = 0
        preferenceCreateCount = 0
        preferenceRemoveCount = 0
        regenerateAfterSmartCount = 0
        rerouteSuccessCount = 0
        rerouteAttemptCount = 0
        unknownCapabilityCount = 0
        catalogMismatchCount = 0
        decisionStableCount = 0
        decisionChangedCount = 0
        modeUsage = [:]
        contextPlanUsage = [:]
        taskOverrideCounts = [:]
        lastWinnerByClass = [:]
        objectWillChange.send()
    }
}
