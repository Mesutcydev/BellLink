import Foundation

/// On-device Smart Route engine. Deterministic for identical inputs. No network.
struct RoutingEngine: Sendable {
    private let analyzer = RequestAnalyzer()
    private let filter = HardCandidateFilter()
    private let scorer = CandidateScorer()
    private let contextPlanner = ContextPlanner()

    func route(
        _ input: RoutingInput,
        history: [LLMMessage] = [],
        estimateCost: ((String) -> Double)? = nil
    ) -> RoutingDecision? {
        let profile = analyzer.analyze(input)
        let strategy = analyzer.responseStrategy(for: profile)
        let contextPlan = contextPlanner.plan(
            history: history,
            profile: profile,
            hasImages: input.hasImages
        )

        let pool = CandidateCatalogBuilder.candidates(
            connected: input.connectedProviderIDs,
            customConfigured: input.customEndpointConfigured,
            toolsEnabled: input.toolsEnabled
        )

        let filterResult = filter.filter(candidates: pool, profile: profile, policy: input.policy)
        var eligible = filterResult.eligible

        if input.policy.mode == .privateMode {
            let privateEligible = eligible.filter(\.isPrivatePath)
            if !privateEligible.isEmpty {
                eligible = privateEligible
            }
        }

        // Avoided models: drop when a non-avoided alternative remains (never empty the set by force).
        let avoided = RoutingPreferenceStore.avoidedModelKeys
        let withoutAvoided = eligible.filter { !avoided.contains($0.id) }
        if !withoutAvoided.isEmpty {
            eligible = withoutAvoided
        }

        let continuityBoost = RoutingPreferenceStore.continuityPreferred

        guard !eligible.isEmpty else {
            return nil
        }

        let scored = scorer.score(
            candidates: eligible,
            profile: profile,
            policy: input.policy,
            continuityProviderID: input.currentProviderID,
            continuityModelID: input.currentModelID,
            continuityWeight: continuityBoost ? 0.42 : 0.28
        )
        guard let winner = scored.first else { return nil }

        let fallbacks = scored.dropFirst().prefix(3).map {
            RoutingFallback(
                providerID: $0.candidate.providerID,
                modelID: $0.candidate.modelID,
                reason: "Capability-compatible alternative"
            )
        }

        let costUSD = estimateCost?(winner.candidate.providerID)
        let cost = CostEstimate(
            likelyUSD: costUSD.flatMap { $0 > 0 ? $0 : nil },
            isExact: false,
            note: "Estimate only — not an exact charge"
        )

        let latency = LatencyEstimate(
            classLabel: winner.candidate.speed >= 9 ? "Fast" : (winner.candidate.speed <= 5 ? "Slow" : "Typical"),
            note: nil
        )

        let keptContinuity = input.currentProviderID == winner.candidate.providerID
            && input.currentModelID == winner.candidate.modelID
        let bullets = buildBullets(
            profile: profile,
            policy: input.policy,
            winner: winner.candidate,
            keptContinuity: keptContinuity,
            contextPlan: contextPlan
        )
        let summary = buildSummary(
            profile: profile,
            policy: input.policy,
            winner: winner.candidate,
            cost: cost.likelyUSD
        )

        var timeline: [RouteTimelineStep] = [
            RouteTimelineStep(title: "Understood intent", detail: profile.primaryTask.userLabel),
            RouteTimelineStep(title: "Applied mode", detail: input.policy.mode.title),
            RouteTimelineStep(
                title: "Required capabilities",
                detail: profile.requiredCapabilities.map(\.rawValue).sorted().joined(separator: ", ")
            ),
            RouteTimelineStep(
                title: "Hard-filtered candidates",
                detail: "\(eligible.count) eligible · \(filterResult.excluded.count) excluded"
            ),
            RouteTimelineStep(title: "Context plan", detail: contextPlan.strategy.userLabel),
            RouteTimelineStep(
                title: "Selected route",
                detail: "\(ProviderBrand.friendlyName(forID: winner.candidate.providerID)) · \(winner.candidate.modelID)"
            )
        ]
        if let pref = input.policy.preferenceExplanation {
            timeline.insert(RouteTimelineStep(title: "Applied your preferences", detail: pref), at: 2)
        }

        var summaries: [RoutingCandidateSummary] = scored.prefix(8).enumerated().map { index, item in
            RoutingCandidateSummary(
                providerID: item.candidate.providerID,
                modelID: item.candidate.modelID,
                status: index == 0 ? "Selected" : "Capable",
                exclusionReason: nil
            )
        }
        summaries.append(contentsOf: filterResult.excluded.prefix(8).map {
            RoutingCandidateSummary(
                providerID: $0.providerID,
                modelID: $0.modelID,
                status: "Excluded",
                exclusionReason: $0.reason
            )
        })

        let catalogVersion = CandidateCatalogBuilder.snapshot().dataVersion

        return RoutingDecision(
            requestID: UUID(),
            providerID: winner.candidate.providerID,
            modelID: winner.candidate.modelID,
            endpointID: winner.candidate.providerID == "custom" ? "custom" : nil,
            responseStrategy: strategy,
            primaryTask: profile.primaryTask,
            requiredCapabilities: Array(profile.requiredCapabilities),
            mode: input.policy.mode,
            estimatedCost: cost,
            expectedLatency: latency,
            fallbacks: Array(fallbacks),
            confidence: min(1, profile.confidence + 0.1),
            explanation: RoutingExplanation(summary: summary, bullets: bullets, timeline: timeline),
            candidateSummaries: summaries,
            contextPlan: contextPlan,
            preferenceInfluence: input.policy.preferenceExplanation,
            policyVersion: RoutingDecision.policyVersion,
            catalogVersion: catalogVersion,
            createdAt: Date()
        )
    }

    func failureExplanation(for input: RoutingInput) -> String {
        let profile = analyzer.analyze(input)
        let pool = CandidateCatalogBuilder.candidates(
            connected: input.connectedProviderIDs,
            customConfigured: input.customEndpointConfigured,
            toolsEnabled: input.toolsEnabled
        )
        let result = filter.filter(candidates: pool, profile: profile, policy: input.policy)
        if pool.isEmpty {
            return "No connected providers. Connect an API key to use Smart Route."
        }
        if let first = result.excluded.first {
            return "No valid route. \(first.reason). Adjust providers, privacy, or attachments."
        }
        return "No valid Smart Route for this request."
    }

    private func buildBullets(
        profile: RoutingRequestProfile,
        policy: RoutingPolicy,
        winner: RoutingCandidate,
        keptContinuity: Bool,
        contextPlan: ContextPlan
    ) -> [String] {
        var bullets = [
            "Task: \(profile.primaryTask.userLabel)",
            "\(policy.mode.title) mode",
            "Context: \(contextPlan.strategy.userLabel)"
        ]
        if keptContinuity {
            bullets.append("Kept current model for conversation continuity")
        }
        if let pref = policy.preferenceExplanation {
            bullets.append(pref)
        }
        if profile.requiresVision {
            bullets.append("Vision required")
        }
        if winner.isPrivatePath {
            bullets.append("Private / custom path preferred")
        }
        return bullets
    }

    private func buildSummary(
        profile: RoutingRequestProfile,
        policy: RoutingPolicy,
        winner: RoutingCandidate,
        cost: Double?
    ) -> String {
        var parts = [
            "Selected for \(profile.primaryTask.userLabel.lowercased())",
            "\(policy.mode.title.lowercased()) mode"
        ]
        if let pref = policy.preferenceExplanation {
            parts.append(pref.replacingOccurrences(of: "You usually prefer ", with: "you usually prefer "))
        }
        var text = parts.joined(separator: ", ") + "."
        if let cost, cost > 0 {
            text += " Estimated cost about \(cost.formatted(.currency(code: "USD").precision(.fractionLength(2...3)))) (not an exact charge)."
        }
        _ = winner
        return text
    }
}
