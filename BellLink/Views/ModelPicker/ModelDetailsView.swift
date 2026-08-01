import SwiftUI

/// Technical metadata sheet — verified catalog fields only.
struct ModelDetailsView: View {
    let provider: any LLMProvider
    let modelID: String
    let isReady: Bool
    let needsKey: Bool

    private var caps: ModelCapabilities { provider.capabilities(for: modelID) }
    private var brand: ProviderBrand.Identity { ProviderBrand.identity(for: provider.id) }

    var body: some View {
        List {
            Section {
                HStack(spacing: 12) {
                    ProviderLogo(providerID: provider.id, size: .header)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(ModelDisplayName.friendly(modelID))
                            .font(.headline)
                        Text(brand.friendlyName)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }

            Section("Details") {
                LabeledContent("Provider", value: brand.companyName ?? brand.friendlyName)
                LabeledContent("Model ID") {
                    Text(modelID)
                        .font(.footnote.monospaced())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                LabeledContent("Availability", value: availabilityLabel)
            }

            Section("Capabilities") {
                capabilityRow("Tools", caps.supportsTools)
                capabilityRow("Vision", caps.supportsImageInput)
                capabilityRow("Reasoning summary", caps.supportsReasoningSummary)
                capabilityRow("Forced tool choice", caps.supportsForcedToolChoice)
                capabilityRow("Parallel tool calls", caps.supportsParallelToolCalls)
            }

            if needsKey {
                Section {
                    Text("An API key is required before this model can run.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .listStyle(.insetGrouped)
        .bellListScreen(title: "Model details")
    }

    private var availabilityLabel: String {
        if needsKey { return "API key required" }
        if isReady { return "Ready" }
        return "Unavailable"
    }

    private func capabilityRow(_ title: String, _ on: Bool) -> some View {
        LabeledContent(title) {
            Text(on ? "Yes" : "No")
                .foregroundStyle(on ? Theme.ok : .secondary)
        }
    }
}
