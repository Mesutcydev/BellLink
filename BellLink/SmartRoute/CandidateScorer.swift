import Foundation

struct ScoredCandidate: Sendable, Equatable {
    let candidate: RoutingCandidate
    let score: Double
}

struct CandidateScorer: Sendable {
    func score(
        candidates: [RoutingCandidate],
        profile: RoutingRequestProfile,
        policy: RoutingPolicy,
        continuityProviderID: String? = nil,
        continuityModelID: String? = nil,
        continuityWeight: Double = 0.28
    ) -> [ScoredCandidate] {
        let weights = weights(for: policy.mode, task: profile.primaryTask)
        let avoided = RoutingPreferenceStore.avoidedModelKeys
        return candidates.map { candidate in
            var value = 0.0
            value += Double(candidate.quality) / 10.0 * weights.quality
            value += Double(candidate.speed) / 10.0 * weights.latency
            value += Double(candidate.economy) / 10.0 * weights.cost
            value += taskFit(candidate, profile: profile) * weights.taskFit
            value += Double(candidate.coding) / 10.0 * weights.coding
            value += 0.2 * weights.reliability // neutral prior — no punishment for new models

            if let pref = policy.preferredProviderID, pref == candidate.providerID {
                value += 0.35
            }
            if policy.mode == .privateMode, candidate.isPrivatePath {
                value += 0.45
            }
            if profile.preferredCapabilities.contains(.coding), candidate.capabilities.contains(.coding) {
                value += 0.1
            }
            if profile.preferredCapabilities.contains(.reasoning), candidate.capabilities.contains(.reasoning) {
                value += 0.08
            }
            // Short-question speed preference (learned).
            if RoutingPreferenceStore.preferFastForShort,
               profile.estimatedInputTokens < 80,
               profile.primaryTask == .casualChat {
                value += Double(candidate.speed) / 10.0 * 0.15
            }
            // Conversation continuity: keep current route when still hard-eligible.
            if let cp = continuityProviderID, let cm = continuityModelID,
               candidate.providerID == cp, candidate.modelID == cm {
                value += continuityWeight
            }
            if avoided.contains(candidate.id) {
                value -= 0.55
            }

            // Stable tie-break: provider id then model id
            let tie = Double(stableHash("\(candidate.providerID)|\(candidate.modelID)")) / Double(UInt64.max) * 0.001
            return ScoredCandidate(candidate: candidate, score: value + tie)
        }
        .sorted { $0.score > $1.score }
    }

    private struct Weights {
        var quality: Double
        var reliability: Double
        var latency: Double
        var cost: Double
        var taskFit: Double
        var coding: Double
    }

    private func weights(for mode: SmartRouteMode, task: RoutingTask) -> Weights {
        switch mode {
        case .balanced:
            return Weights(quality: 0.30, reliability: 0.20, latency: 0.20, cost: 0.10, taskFit: 0.20, coding: task == .coding ? 0.15 : 0.05)
        case .best:
            return Weights(quality: 0.45, reliability: 0.20, latency: 0.10, cost: 0.05, taskFit: 0.20, coding: 0.10)
        case .fast:
            return Weights(quality: 0.15, reliability: 0.20, latency: 0.40, cost: 0.10, taskFit: 0.15, coding: 0.05)
        case .budget:
            return Weights(quality: 0.15, reliability: 0.15, latency: 0.15, cost: 0.40, taskFit: 0.15, coding: 0.05)
        case .privateMode:
            return Weights(quality: 0.25, reliability: 0.20, latency: 0.15, cost: 0.10, taskFit: 0.15, coding: 0.10)
        case .coding:
            return Weights(quality: 0.20, reliability: 0.15, latency: 0.15, cost: 0.10, taskFit: 0.15, coding: 0.40)
        }
    }

    private func taskFit(_ candidate: RoutingCandidate, profile: RoutingRequestProfile) -> Double {
        switch profile.primaryTask {
        case .coding, .debugging:
            return Double(candidate.coding) / 10.0
        case .deepReasoning:
            return Double(candidate.planning) / 10.0
        case .visualAnalysis:
            return candidate.capabilities.contains(.vision) ? 1.0 : 0.0
        case .translation, .summarization, .writing, .casualChat, .research, .unknown:
            return Double(candidate.quality) / 10.0
        }
    }

    private func stableHash(_ string: String) -> UInt64 {
        var hash: UInt64 = 5381
        for byte in string.utf8 {
            hash = ((hash << 5) &+ hash) &+ UInt64(byte)
        }
        return hash
    }
}
