import SwiftUI

/// Tool permissions destination — same grouped language as Settings.
struct ToolsSettingsView: View {
    @ObservedObject var engine: AgentEngine

    var body: some View {
        List {
            Section {
                Toggle("Allow model tools", isOn: $engine.toolsEnabled)
            } footer: {
                Text("Only enabled tools are offered to supported models. A disabled tool call is rejected before it runs.")
            }

            Section {
                toolToggle(
                    "Current Time",
                    subtitle: "Get the current time for a location",
                    systemImage: "clock",
                    isOn: $engine.currentTimeToolEnabled
                )
                toolToggle(
                    "Calculator",
                    subtitle: "Perform basic arithmetic on-device",
                    systemImage: "plus.forwardslash.minus",
                    isOn: $engine.calculatorToolEnabled
                )
                toolToggle(
                    "Web Search",
                    subtitle: "Send a query to a public search endpoint",
                    systemImage: "magnifyingglass",
                    isOn: $engine.webSearchToolEnabled
                )
                toolToggle(
                    "URL Reader",
                    subtitle: "Read bounded text from a public HTTPS URL",
                    systemImage: "link",
                    isOn: $engine.urlReaderToolEnabled
                )
            } header: {
                BellSectionHeader(title: "Per-tool access")
            } footer: {
                BellFooterText(
                    text: "URL Reader is off by default. It resolves and rejects private, local, reserved, and metadata addresses; rechecks redirects; and stops oversized downloads."
                )
            }
            .disabled(!engine.toolsEnabled)
        }
        .listStyle(.insetGrouped)
        .bellListScreen(title: "Tools")
    }

    private func toolToggle(
        _ title: LocalizedStringKey,
        subtitle: LocalizedStringKey,
        systemImage: String,
        isOn: Binding<Bool>
    ) -> some View {
        Toggle(isOn: isOn) {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } icon: {
                Image(systemName: systemImage)
                    .foregroundStyle(Theme.interactive)
            }
        }
    }
}

#Preview {
    NavigationStack {
        ToolsSettingsView(engine: AgentEngine())
    }
}
