import SwiftUI

struct ComposerModelPickerButton<MenuContent: View>: View {
    let title: String
    let subtitle: String?
    let isReady: Bool
    let ink: Color
    var showsSmartRouteChrome: Bool = false
    /// Icon + chevron only — keeps the collapsed 14 Pro row from crushing the editor.
    var compact: Bool = false
    @ViewBuilder let menuContent: () -> MenuContent

    var body: some View {
        Menu {
            menuContent()
        } label: {
            HStack(spacing: 4) {
                if showsSmartRouteChrome {
                    Image(systemName: "arrow.triangle.branch")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.brandYellow)
                }
                if !compact {
                    Text(title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(isReady ? ink : ink.opacity(0.48))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .truncationMode(.tail)

                    if let subtitle, !subtitle.isEmpty {
                        Text("·")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(ink.opacity(0.48))
                        Text(subtitle)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(ink.opacity(0.48))
                            .lineLimit(1)
                    }
                }

                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(ink.opacity(0.48))
            }
            .padding(.horizontal, showsSmartRouteChrome ? (compact ? 8 : 10) : 4)
            .padding(.vertical, showsSmartRouteChrome ? 6 : 0)
            .frame(minHeight: ComposerMetrics.controlSize)
            .background {
                if showsSmartRouteChrome {
                    Capsule(style: .continuous)
                        .fill(.ultraThinMaterial)
                        .overlay {
                            Capsule(style: .continuous)
                                .strokeBorder(GlassChrome.controlStroke, lineWidth: 0.7)
                        }
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .menuOrder(.fixed)
        .accessibilityHint("Shows quick model choices")
    }
}

struct ComposerQuickModelMenu: View {
    let smartRoutingEnabled: Bool
    let routingStrategy: RoutingStrategy
    let recentModels: [QuickModelChoice]
    let activeProviderTitle: String
    let activeProviderModels: [QuickModelChoice]
    let onSelectRouting: (RoutingStrategy) -> Void
    let onSelectModel: (QuickModelChoice) -> Void
    let onBrowseAll: () -> Void

    var body: some View {
        Menu {
            ForEach(RoutingStrategy.allCases) { strategy in
                Button {
                    onSelectRouting(strategy)
                } label: {
                    if smartRoutingEnabled && routingStrategy == strategy {
                        Label(strategy.profileName, systemImage: "checkmark")
                    } else {
                        Text(strategy.profileName)
                    }
                }
            }
        } label: {
            Label("Smart Route", systemImage: "arrow.triangle.branch")
        }

        if !recentModels.isEmpty {
            Section("Recent") {
                ForEach(recentModels) { choice in
                    modelButton(choice)
                }
            }
        }

        if !activeProviderModels.isEmpty {
            Section(activeProviderTitle) {
                ForEach(activeProviderModels) { choice in
                    modelButton(choice)
                }
            }
        }

        Divider()

        Button(action: onBrowseAll) {
            Label("Browse all models…", systemImage: "square.grid.2x2")
        }
    }

    private func modelButton(_ choice: QuickModelChoice) -> some View {
        Button {
            onSelectModel(choice)
        } label: {
            if choice.isSelected {
                Label(choice.title, systemImage: "checkmark")
            } else {
                Text(choice.title)
            }
        }
    }
}

struct QuickModelChoice: Identifiable {
    let providerID: String
    let modelID: String
    var isSelected = false

    var id: String { "\(providerID)::\(modelID)" }
    var title: String { ModelDisplayName.friendly(modelID) }
}
