import Foundation

/// Privacy-safe local reliability / Accepted Routing Rate signals. Never stores prompts.
@MainActor
final class ReliabilityStore: ObservableObject {
    static let shared = ReliabilityStore()

    private let defaults = UserDefaults.standard
    private let autoKey = "reliability.autoRouted"
    private let overrideKey = "reliability.immediateOverrides"
    private let rerouteKey = "reliability.reroutes"

    @Published private(set) var autoRoutedCount: Int = 0
    @Published private(set) var immediateOverrideCount: Int = 0
    @Published private(set) var rerouteCount: Int = 0

    private init() {
        autoRoutedCount = defaults.integer(forKey: autoKey)
        immediateOverrideCount = defaults.integer(forKey: overrideKey)
        rerouteCount = defaults.integer(forKey: rerouteKey)
    }

    /// Accepted Routing Rate: Auto routes not immediately overridden.
    var acceptedRoutingRate: Double? {
        guard autoRoutedCount > 0 else { return nil }
        let accepted = max(0, autoRoutedCount - immediateOverrideCount)
        return Double(accepted) / Double(autoRoutedCount)
    }

    func recordAutoRoute() {
        autoRoutedCount += 1
        defaults.set(autoRoutedCount, forKey: autoKey)
    }

    func recordImmediateOverride() {
        immediateOverrideCount += 1
        defaults.set(immediateOverrideCount, forKey: overrideKey)
    }

    func recordReroute(from: String, to: String) {
        _ = from
        _ = to
        rerouteCount += 1
        defaults.set(rerouteCount, forKey: rerouteKey)
    }
}
