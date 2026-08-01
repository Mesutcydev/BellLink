import SwiftUI

/// Always-available product trust center.
struct TrustCenterView: View {
    @ObservedObject var engine: AgentEngine

    var body: some View {
        List {
            Section {
                Text("Why you can trust Bell Link")
                    .font(.title3.weight(.semibold))
                Text("Bell Link is the intelligent layer between you and AI — not a middleman for your conversations.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .listRowBackground(Color.clear)

            Section {
                trustRow(
                    icon: "key.fill",
                    title: "API keys stay in the iOS Keychain",
                    detail: "Keys sync with iCloud Keychain when available. They are not stored in plain UserDefaults or uploaded to Bell Link servers."
                )
                trustRow(
                    icon: "arrow.up.forward.app",
                    title: "Requests go directly to your provider",
                    detail: "Example path right now: \(ProviderPrivacy.destinationHost(for: engine.activeProviderID))."
                )
                trustRow(
                    icon: "eye.slash",
                    title: "Bell Link does not proxy conversations",
                    detail: "There is no Bell Link chat backend that receives your prompts, replies, or attachments."
                )
                trustRow(
                    icon: "slider.horizontal.3",
                    title: "You remain in control of routing",
                    detail: "Override Smart Route anytime, pin a model, change routing profiles, or turn Smart Route off."
                )
                trustRow(
                    icon: "dollarsign.circle",
                    title: "You pay providers — not Bell Link for model usage",
                    detail: "Usage estimates reflect provider token metadata. Bell Link does not markup or resell API calls."
                )
            } header: {
                BellSectionHeader(title: "Trust pillars")
            }

            Section {
                HStack(spacing: 12) {
                    ProviderLogoView(
                        providerID: engine.activeProviderID,
                        size: .medium,
                        presentation: .contained,
                        accessibilityHidden: true
                    )
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ProviderBrand.friendlyName(forID: engine.activeProviderID))
                            .font(.body.weight(.medium))
                        Text(ProviderPrivacy.destinationHost(for: engine.activeProviderID))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Active destination \(ProviderBrand.friendlyName(forID: engine.activeProviderID)), \(ProviderPrivacy.destinationHost(for: engine.activeProviderID))")

                LabeledContent("Smart Route") {
                    Text(engine.smartRoutingEnabled ? "On · \(engine.routingStrategy.profileName)" : "Off · manual model")
                        .font(.footnote.weight(.medium))
                }
            } header: {
                BellSectionHeader(title: "Right now")
            } footer: {
                Text("Transparent · Predictable · Reversible — every automatic decision should be explainable and overridable. Provider marks are trademarks of their owners — Bell Link is not affiliated.")
            }

            Section {
                LabeledContent("App") {
                    Text("\(SmartRoutePolicyManifest.appMarketingVersion) (\(SmartRoutePolicyManifest.appBuild))")
                        .font(.caption.monospacedDigit())
                }
                LabeledContent("Policy") {
                    Text(SmartRoutePolicyManifest.policyVersion)
                        .font(.caption.monospaced())
                }
                LabeledContent("Catalog") {
                    Text(SmartRoutePolicyManifest.catalogStamp)
                        .font(.caption.monospacedDigit())
                }
                LabeledContent("Observation epoch") {
                    Text("\(SmartRoutePolicyManifest.observationEpoch)")
                        .font(.caption.monospacedDigit())
                }
                LabeledContent("Policy changes") {
                    Text(SmartRoutePolicyManifest.policyChangesSummary)
                        .font(.caption)
                }
            } header: {
                BellSectionHeader(title: "Routing release stamp")
            } footer: {
                Text("Maps this build to routing behavior. If routes feel different after an update, compare policy, catalog, and provider availability—not guesswork.")
            }
        }
        .listStyle(.insetGrouped)
        .bellListScreen(title: "Trust")
    }

    private func trustRow(icon: String, title: String, detail: String) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.body.weight(.semibold))
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: icon)
                .foregroundStyle(Theme.brand)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}
