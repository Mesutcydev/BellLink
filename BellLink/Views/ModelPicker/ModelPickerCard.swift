import SwiftUI

// MARK: - Provider section header (logo once, collapsible)

struct ProviderSectionHeader: View {
    let providerID: String
    let title: String
    let subtitle: String
    let status: ProviderConnectionStatus
    var isExpanded: Bool = true
    var showsChevron: Bool = true
    var onToggle: (() -> Void)? = nil
    var onAction: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Button {
                onToggle?()
            } label: {
                HStack(alignment: .center, spacing: 10) {
                    if showsChevron {
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.tertiary)
                            .rotationEffect(.degrees(isExpanded ? 90 : 0))
                            .frame(width: 12)
                            .accessibilityHidden(true)
                    }

                    ProviderLogoView(
                        providerID: providerID,
                        size: .medium,
                        presentation: .contained,
                        accessibilityHidden: true
                    )
                    .frame(width: 36, height: 36)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .textCase(.none)
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .textCase(.none)
                            .lineLimit(2)
                    }

                    Spacer(minLength: 8)

                    statusLabel
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(onToggle == nil)

            statusAction
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint(accessibilityHint)
    }

    @ViewBuilder
    private var statusLabel: some View {
        switch status {
        case .setupRequired:
            EmptyView()
        case .connected:
            Image(systemName: "checkmark.circle.fill")
                .font(.caption)
                .foregroundStyle(Theme.ok)
                .accessibilityLabel("Connected")
        case .onDevice:
            Text("On Device")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
        case .available:
            Text("Ready")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.ok)
        case .manage:
            EmptyView()
        case .unavailable(let reason):
            Text(reason)
                .font(.caption2)
                .foregroundStyle(.orange)
                .lineLimit(2)
        }
    }

    @ViewBuilder
    private var statusAction: some View {
        switch status {
        case .setupRequired:
            Button("Add Key") { onAction?() }
                .font(.caption.weight(.semibold))
                .buttonStyle(.borderless)
        case .manage:
            Button("Manage") { onAction?() }
                .font(.caption.weight(.semibold))
                .buttonStyle(.borderless)
        case .connected, .available:
            if onAction != nil {
                Button("Key") { onAction?() }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .buttonStyle(.borderless)
            }
        case .onDevice, .unavailable:
            EmptyView()
        }
    }

    private var accessibilityLabel: String {
        var parts = [title, subtitle]
        switch status {
        case .setupRequired: parts.append("Add Key")
        case .connected: parts.append("Connected")
        case .onDevice: parts.append("On Device")
        case .available: parts.append("Ready")
        case .manage: parts.append("Manage")
        case .unavailable(let reason): parts.append(reason)
        }
        return parts.joined(separator: ". ")
    }

    private var accessibilityHint: String {
        if onToggle != nil {
            return isExpanded ? "Collapse models" : "Expand models"
        }
        if status == .setupRequired { return "Opens provider setup" }
        return ""
    }
}

enum ProviderConnectionStatus: Equatable {
    case connected
    case setupRequired
    case onDevice
    case available
    case manage
    case unavailable(String)
}

// MARK: - Compact model row

struct CompactModelRow: View {
    let title: String
    let description: String
    let badges: [ModelCapability]
    var selected: Bool = false
    var subdued: Bool = false
    var showsMemory: Bool = false

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline.weight(selected ? .semibold : .regular))
                    .foregroundStyle(.primary)
                    .lineLimit(2)

                Text(description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)

                if !badges.isEmpty {
                    ModelBadgeRow(badges: badges)
                }
            }

            Spacer(minLength: 8)

            if selected {
                Image(systemName: "checkmark")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
            }
            if showsMemory {
                Image(systemName: "brain.head.profile")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 2)
        .opacity(subdued ? 0.75 : 1)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            ModelCatalogPresentation.accessibilitySummary(
                modelName: title,
                description: description,
                badges: badges,
                selected: selected,
                needsSetup: subdued && !selected,
                unavailable: false
            )
        )
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Smart routing toggle (native)

struct SmartRoutingRow: View {
    @Binding var isOn: Bool
    var readinessLabel: String? = nil

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Smart Route")
                Text(readinessLabel ?? "Best connected model per request")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
    }
}
