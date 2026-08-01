import Foundation

/// Versioned routing policy artifact. Policy changes require an explicit promotion — not ad-hoc tweaks.
/// Binding contract: `docs/smart-route/ROUTING_STABILITY_CHARTER.md`  
/// Evidence history: `docs/smart-route/POLICY_CHANGELOG.md`
///
/// Treat this as a **release artifact** alongside the app version. Every Bell Link
/// ship should record a stamp (see `docs/smart-route/releases/`) so “routing changed”
/// can be attributed to policy, catalog, or provider availability — not guesswork.
enum SmartRoutePolicyManifest {
    /// Smart Route product / feature tag.
    static let productVersion = "2.1"

    /// Scoring + filter policy identifier embedded in every `RoutingDecision`.
    static let policyVersion = "smart-route-2.1"

    /// Calendar stamp for the shipping catalog baseline (YYYY.MM.DD).
    static let catalogStamp = "2026.07.25"

    /// Observation epoch — bump only when resetting content-free insight baselines.
    static let observationEpoch = 1

    /// Human summary of policy delta since previous ship ("None" while frozen).
    static let policyChangesSummary = "None"

    /// Policy surface is frozen; only 2.1.1-class changes allowed without promotion.
    static let policyChanges: PolicyChangeState = .frozen

    enum PolicyChangeState: String, Sendable {
        case frozen
        case openForEvidence // reserved for a future 2.2 investigation branch
    }

    /// App marketing version from the main bundle (e.g. 1.0).
    static var appMarketingVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
    }

    /// App build number from the main bundle (e.g. 2026072503).
    static var appBuild: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "—"
    }

    /// Release stamp — map a Bell Link build to routing behavior.
    static var releaseStamp: String {
        """
        Bell Link \(appMarketingVersion) (\(appBuild))
        Smart Route Policy: \(policyVersion)
        Catalog: \(catalogStamp)
        Observation Epoch: \(observationEpoch)
        Policy Changes: \(policyChangesSummary)
        """
    }

    /// Human-readable freeze card for docs / diagnostics.
    static var freezeCard: String {
        """
        Smart Route \(productVersion)
        Policy: \(policyVersion)
        Catalog: \(catalogStamp)
        Observation Epoch: \(observationEpoch)
        Policy Changes: \(policyChanges.rawValue.capitalized)
        """
    }

    /// Promotion ladder (process, not automatic). See Routing Stability Charter.
    enum Promotion: String, CaseIterable, Sendable {
        /// UI polish, bug fixes, TTFT tuning, catalog refreshes, documentation.
        case patch = "2.1.1"
        /// Only if observation shows a statistically meaningful routing improvement.
        case minor = "2.2"
        /// New routing philosophy (e.g. adaptive semantic routing) — not incremental heuristics.
        case major = "3.0"
    }

    /// Eight charter gates — every policy merge must satisfy these.
    static let stabilityCharter: [String] = [
        "Improve at least one measured metric",
        "Not regress hard capability safety",
        "Preserve or improve Decision Stability",
        "Keep routing explanations truthful",
        "Preserve manual override semantics",
        "Pass the full routing fixture suite",
        "Increment the policy version",
        "Document why the change exists"
    ]
}
