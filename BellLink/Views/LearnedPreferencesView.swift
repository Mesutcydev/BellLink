import SwiftUI

/// Inspectable, reversible Smart Route learning + local observation insights.
struct LearnedPreferencesView: View {
    @ObservedObject private var store = RoutingPreferenceStore.shared
    @ObservedObject private var reliability = ReliabilityStore.shared
    @ObservedObject private var observation = RoutingObservationStore.shared
    @State private var confirmReset = false
    @State private var confirmResetInsights = false

    var body: some View {
        List {
            Section {
                Toggle("Learn from my overrides", isOn: $store.learningEnabled)
                Toggle("Keep current model on follow-ups", isOn: $store.keepContinuityDuringFollowUps)
                Toggle("Prefer faster models for short questions", isOn: $store.preferFasterForShortQuestions)
            } header: {
                BellSectionHeader(title: "Learning")
            } footer: {
                Text("Bell Link learns on this device only. Preferences never include message text, and you can reverse every rule.")
            }

            Section {
                if store.rules.isEmpty {
                    Text("No learned preferences yet. Manually choosing a model after Smart Route can teach a preference for similar tasks.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(store.rules) { rule in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(rule.title)
                                .font(.subheadline.weight(.semibold))
                            Text(rule.detail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .swipeActions(edge: .trailing) {
                            Button("Remove", role: .destructive) {
                                store.removeRule(rule)
                            }
                        }
                        .contextMenu {
                            Button("Remove rule", role: .destructive) {
                                store.removeRule(rule)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            } header: {
                BellSectionHeader(title: "What Bell Link learned")
            } footer: {
                Text("Swipe a rule to remove it. Removing a preference takes effect on the next Smart Route decision.")
            }

            Section {
                insightRow("App", value: "\(SmartRoutePolicyManifest.appMarketingVersion) (\(SmartRoutePolicyManifest.appBuild))")
                insightRow("Policy", value: SmartRoutePolicyManifest.policyVersion)
                insightRow("Catalog", value: SmartRoutePolicyManifest.catalogStamp)
                insightRow("Observation epoch", value: "\(SmartRoutePolicyManifest.observationEpoch)")
                insightRow("Policy changes", value: SmartRoutePolicyManifest.policyChangesSummary)
                insightRow("Accepted routing rate", value: arrText)
                insightRow("Decision stability", value: stabilityText)
                insightRow("Explain opens", value: "\(observation.explainOpenCount)")
                insightRow("Manual overrides", value: "\(reliability.immediateOverrideCount)")
                insightRow("Live reroutes", value: rerouteText)
                insightRow("Avoid model", value: "\(observation.avoidModelCount)")
                insightRow("Preference creates / removes", value: "\(observation.preferenceCreateCount) / \(observation.preferenceRemoveCount)")
                insightRow("Regenerate after Smart", value: "\(observation.regenerateAfterSmartCount)")
                if let topMode = observation.modeUsage.max(by: { $0.value < $1.value }) {
                    insightRow("Most-used mode", value: "\(topMode.key) (\(topMode.value))")
                }
                if let topContext = observation.contextPlanUsage.max(by: { $0.value < $1.value }) {
                    insightRow("Most-used context plan", value: "\(topContext.key) (\(topContext.value))")
                }
            } header: {
                BellSectionHeader(title: "On-device insights")
            } footer: {
                Text("Local counters only — route categories, timings, and actions. Decision stability compares winners for the same request class (mode, task, capabilities, connected providers)—never message text. Policy \(SmartRoutePolicyManifest.policyVersion) is frozen.")
            }

            Section {
                Button("Reset all learned preferences", role: .destructive) {
                    confirmReset = true
                }
                Button("Reset on-device insights", role: .destructive) {
                    confirmResetInsights = true
                }
            } header: {
                BellSectionHeader(title: "Reset")
            }
        }
        .listStyle(.insetGrouped)
        .bellListScreen(title: "Learned Preferences")
        .confirmationDialog("Reset all learned preferences?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Reset all", role: .destructive) { store.resetAll() }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Reset on-device insights?", isPresented: $confirmResetInsights, titleVisibility: .visible) {
            Button("Reset insights", role: .destructive) { observation.resetAll() }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var arrText: String {
        if let rate = reliability.acceptedRoutingRate {
            return rate.formatted(.percent.precision(.fractionLength(0)))
        }
        return "Not enough data"
    }

    private var rerouteText: String {
        if let rate = observation.rerouteSuccessRate {
            return "\(observation.rerouteAttemptCount) · \(rate.formatted(.percent.precision(.fractionLength(0)))) recovered"
        }
        return "\(observation.rerouteAttemptCount)"
    }

    private var stabilityText: String {
        if let rate = observation.decisionStabilityRate {
            return rate.formatted(.percent.precision(.fractionLength(0)))
                + " · \(observation.decisionStableCount)/\(observation.decisionStableCount + observation.decisionChangedCount)"
        }
        return "Not enough data"
    }

    private func insightRow(_ title: String, value: String) -> some View {
        LabeledContent(title) {
            Text(value)
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }
}
