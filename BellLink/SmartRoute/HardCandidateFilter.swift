import Foundation

/// Hard capability / policy filter. Never reintroduces excluded candidates.
struct HardCandidateFilter: Sendable {
    func filter(
        candidates: [RoutingCandidate],
        profile: RoutingRequestProfile,
        policy: RoutingPolicy
    ) -> CandidateFilterResult {
        var eligible: [RoutingCandidate] = []
        var excluded: [HardFilterFailure] = []

        for candidate in candidates {
            if let reason = exclusionReason(candidate, profile: profile, policy: policy) {
                excluded.append(HardFilterFailure(
                    providerID: candidate.providerID,
                    modelID: candidate.modelID,
                    reason: reason
                ))
            } else {
                eligible.append(candidate)
            }
        }

        // CRITICAL INVARIANT: never relax hard filters.
        return CandidateFilterResult(eligible: eligible, excluded: excluded)
    }

    private func exclusionReason(
        _ candidate: RoutingCandidate,
        profile: RoutingRequestProfile,
        policy: RoutingPolicy
    ) -> String? {
        if policy.excludedProviderIDs.contains(candidate.providerID) {
            return "Provider excluded by user policy"
        }
        for capability in profile.requiredCapabilities {
            if !candidate.capabilities.contains(capability) {
                return "Missing required capability: \(capability.rawValue)"
            }
        }
        if profile.requiresVision, !candidate.capabilities.contains(.vision) {
            return "Vision required"
        }
        if profile.requiresTools, !candidate.capabilities.contains(.tools) {
            return "Tools required"
        }
        if policy.mode == .privateMode {
            // Private mode: allow private paths always; cloud only if no private exists later.
            // Hard filter here only blocks when sensitivity is privateOnly and path is not private.
            if profile.sensitivity == .privateOnly, !candidate.isPrivatePath {
                return "Private-only policy rejects cloud path"
            }
        }
        if let max = policy.maxEstimatedCostUSD, max > 0 {
            // Economy 1–10 → rough inverse cost; exclude clearly expensive when Budget+cap.
            if policy.mode == .budget, candidate.economy <= 3, max < 0.05 {
                return "Exceeds strict budget ceiling for this model class"
            }
        }
        return nil
    }
}
