import Foundation

/// DEBUG / developer shadow comparisons. Never stores prompt text.
struct ShadowRoutingComparison: Sendable, Equatable, Identifiable {
    let id: UUID
    let createdAt: Date
    let manualProviderID: String
    let manualModelID: String
    let proposedProviderID: String
    let proposedModelID: String
    let mode: SmartRouteMode
    let primaryTask: RoutingTask
    let confidence: Double
    let providersDiffer: Bool
}

@MainActor
final class ShadowRoutingStore: ObservableObject {
    static let shared = ShadowRoutingStore()

    @Published private(set) var recent: [ShadowRoutingComparison] = []
    private let maxItems = 40
    /// Opt-in; off by default so production UX is unchanged.
    @Published var enabled: Bool = UserDefaults.standard.bool(forKey: "smartRoute.shadowMode") {
        didSet { UserDefaults.standard.set(enabled, forKey: "smartRoute.shadowMode") }
    }

    private init() {}

    func record(manualProvider: String, manualModel: String, decision: RoutingDecision) {
        guard enabled else { return }
        let item = ShadowRoutingComparison(
            id: UUID(),
            createdAt: Date(),
            manualProviderID: manualProvider,
            manualModelID: manualModel,
            proposedProviderID: decision.providerID,
            proposedModelID: decision.modelID,
            mode: decision.mode,
            primaryTask: decision.primaryTask,
            confidence: decision.confidence,
            providersDiffer: manualProvider != decision.providerID || manualModel != decision.modelID
        )
        recent.insert(item, at: 0)
        if recent.count > maxItems {
            recent = Array(recent.prefix(maxItems))
        }
    }
}
