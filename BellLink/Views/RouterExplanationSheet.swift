import SwiftUI

/// Explain sheet for Smart Route — consumes `RoutingDecision` only.
struct RouterExplanationSheet: View {
    let decision: RoutingDecision
    var onChangeModel: (() -> Void)? = nil
    var onOpenTrust: (() -> Void)? = nil
    var onAvoidModel: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                summarySection
                whySection
                timelineSection
                detailsSection
                candidatesSection
                controlSection
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Smart Route")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var summarySection: some View {
        Section {
            HStack(alignment: .top, spacing: 12) {
                ProviderLogoView(
                    providerID: decision.providerID,
                    size: .large,
                    presentation: .providerCard,
                    state: .selected,
                    accessibilityHidden: true
                )
                VStack(alignment: .leading, spacing: 6) {
                    Text(ProviderBrand.friendlyName(forID: decision.providerID))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(ModelDisplayName.friendly(decision.modelID))
                        .font(.title3.weight(.semibold))
                    Text(decision.mode.composerLabel)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.brand)
                    Text(decision.explanation.summary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(ProviderBrand.friendlyName(forID: decision.providerID)), \(ModelDisplayName.friendly(decision.modelID)), \(decision.mode.composerLabel). \(decision.explanation.summary)")
        }
    }

    private var whySection: some View {
        Section {
            ForEach(stableDisplayValues(decision.explanation.bullets)) { item in
                Label(item.value, systemImage: "checkmark.circle")
                    .font(.subheadline)
            }
        } header: {
            BellSectionHeader(title: "Why this route")
        } footer: {
            Text("Plain-language reasons only — Bell Link doesn’t expose internal scores.")
        }
    }

    @ViewBuilder
    private var timelineSection: some View {
        if !decision.explanation.timeline.isEmpty {
            Section {
                ForEach(Array(decision.explanation.timeline.enumerated()), id: \.element.id) { index, step in
                    HStack(alignment: .top, spacing: 12) {
                        timelineMarker(index: index, stepTitle: step.title)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(step.title)
                                .font(.subheadline.weight(.semibold))
                            Text(step.detail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(step.title). \(step.detail)")
                }
            } header: {
                BellSectionHeader(title: "Routing timeline")
            }
        }
    }

    private var detailsSection: some View {
        Section {
            LabeledContent("Mode") { Text(decision.mode.title) }
            LabeledContent("Task") { Text(decision.primaryTask.userLabel) }
            LabeledContent("Strategy") { Text(strategyLabel(decision.responseStrategy)) }
            if let context = decision.contextPlan {
                LabeledContent("Context") {
                    Text(context.strategy.userLabel)
                        .multilineTextAlignment(.trailing)
                }
            }
            LabeledContent("Privacy path") {
                Text(ProviderPrivacy.destinationHost(for: decision.providerID))
                    .multilineTextAlignment(.trailing)
            }
            costRow
            if let latency = decision.expectedLatency {
                LabeledContent("Expected speed") { Text(latency.classLabel) }
            }
            if let pref = decision.preferenceInfluence {
                LabeledContent("Your preference") {
                    Text(pref)
                        .font(.caption)
                        .multilineTextAlignment(.trailing)
                }
            }
            LabeledContent("Policy") {
                Text(decision.policyVersion)
                    .font(.caption.monospaced())
            }
            LabeledContent("Catalog") {
                Text(decision.catalogVersion)
                    .font(.caption.monospaced())
            }
        } header: {
            BellSectionHeader(title: "Details")
        }
    }

    @ViewBuilder
    private var costRow: some View {
        if let cost = decision.estimatedCost?.likelyUSD, cost > 0 {
            LabeledContent("Estimated cost") {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(cost.formatted(.currency(code: "USD").precision(.fractionLength(2...3))))
                        .font(.body.monospacedDigit())
                    Text("Not an exact charge")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        } else {
            LabeledContent("Estimated cost") {
                Text("After usage metadata")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private var candidatesSection: some View {
        if !decision.candidateSummaries.isEmpty {
            Section {
                ForEach(decision.candidateSummaries) { item in
                    HStack(alignment: .top, spacing: 10) {
                        ProviderLogoView(
                            providerID: item.providerID,
                            size: .compact,
                            presentation: .plain,
                            accessibilityHidden: true
                        )
                        VStack(alignment: .leading, spacing: 2) {
                            Text(ModelDisplayName.friendly(item.modelID))
                            Text(ProviderBrand.friendlyName(forID: item.providerID))
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.secondary)
                            Text(ProviderPrivacy.destinationHost(for: item.providerID))
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                            if let reason = item.exclusionReason {
                                Text(reason)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Text(item.status)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(statusColor(item.status))
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(ProviderBrand.friendlyName(forID: item.providerID)), \(ModelDisplayName.friendly(item.modelID)), \(item.status)")
                }
            } header: {
                BellSectionHeader(title: "Candidates")
            } footer: {
                Text("Excluded candidates failed a hard requirement. Capable means eligible under your mode.")
            }
        }
    }

    private var controlSection: some View {
        Section {
            if let onChangeModel {
                Button("Choose a different model") {
                    dismiss()
                    onChangeModel()
                }
            }
            if let onAvoidModel {
                Button("Don’t use this model automatically", role: .destructive) {
                    onAvoidModel()
                    dismiss()
                }
            }
            if let onOpenTrust {
                Button("Why you can trust Bell Link") {
                    dismiss()
                    onOpenTrust()
                }
            }
        } header: {
            BellSectionHeader(title: "Control")
        } footer: {
            Text("Override anytime. Manual choices can teach on-device preferences you can review in Settings.")
        }
    }

    @ViewBuilder
    private func timelineMarker(index: Int, stepTitle: String) -> some View {
        // Official mark only at provider-selection stage — not on every timeline step.
        let isSelectedRoute = stepTitle.localizedCaseInsensitiveContains("selected winner")
            || stepTitle.localizedCaseInsensitiveContains("selected route")
        if isSelectedRoute {
            ProviderLogoView(
                providerID: decision.providerID,
                size: .compact,
                presentation: .routingNode,
                state: .selected,
                accessibilityHidden: true
            )
        } else {
            Text("\(index + 1)")
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(Theme.brand, in: Circle())
                .accessibilityHidden(true)
        }
    }

    private func statusColor(_ label: String) -> Color {
        switch label {
        case "Selected": return Theme.ok
        case "Capable": return Theme.interactive
        default: return Color.secondary
        }
    }

    private func strategyLabel(_ strategy: ResponseStrategy) -> String {
        switch strategy {
        case .directAnswer: return "Direct answer"
        case .clarify: return "Clarify"
        case .toolCall: return "Tool call"
        case .attachmentAnalysis: return "Attachment analysis"
        case .structuredOutput: return "Structured output"
        case .deepReasoning: return "Deep reasoning"
        case .agentWorkflow: return "Agent workflow"
        case .localProcessing: return "Local processing"
        case .safeRefusal: return "Safe refusal"
        }
    }
}
