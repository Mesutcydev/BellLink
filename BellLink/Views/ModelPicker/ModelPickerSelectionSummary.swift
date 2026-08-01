import SwiftUI

/// Compact native summary at the top of the model picker.
struct ModelPickerSelectionSummary: View {
    @ObservedObject var engine: AgentEngine

    var body: some View {
        HStack(spacing: 12) {
            if engine.smartRoutingEnabled {
                Image(systemName: "arrow.triangle.branch")
                    .font(.title3)
                    .foregroundStyle(.tint)
                    .frame(width: 40, height: 40)
                    .accessibilityHidden(true)
            } else {
                ProviderLogoView(
                    providerID: engine.activeProviderID,
                    size: .medium,
                    presentation: .contained,
                    accessibilityHidden: true
                )
                .frame(width: 40, height: 40)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(primaryTitle)
                    .font(.headline)
                    .lineLimit(2)
                Text(secondaryLine)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text(connectionLabel)
                    .font(.caption)
                    .foregroundStyle(connectionReady ? Theme.ok : .secondary)
            }

            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(primaryTitle). \(secondaryLine). \(connectionLabel).")
    }

    private var primaryTitle: String {
        if engine.smartRoutingEnabled { return "Smart Route" }
        return ModelDisplayName.friendly(engine.selectedModel)
    }

    private var secondaryLine: String {
        if engine.smartRoutingEnabled {
            return "\(engine.routingStrategy.profileName) · per message"
        }
        return "\(ProviderBrand.friendlyName(for: engine.activeProvider)) · Manual"
    }

    private var connectionLabel: String {
        if engine.smartRoutingEnabled {
            return SmartRouteReadiness.resolve(engine: engine).label
        }
        return ProviderSetupStateResolver.resolve(
            providerID: engine.activeProviderID,
            engine: engine
        ).accessibilityLabel
    }

    private var connectionReady: Bool {
        if engine.smartRoutingEnabled {
            return SmartRouteReadiness.resolve(engine: engine).isReady
        }
        if case .connected = ProviderSetupStateResolver.resolve(
            providerID: engine.activeProviderID,
            engine: engine
        ) {
            return true
        }
        return false
    }
}

/// Kept for call sites that still resolve picker connection chips.
enum ModelPickerConnectionState: Equatable {
    case connected
    case addKey
    case unavailable(String)
    case onDevice
    case manage
    case routing

    var title: String {
        switch self {
        case .connected: return "Connected"
        case .addKey: return "Add key"
        case .unavailable: return "Needs attention"
        case .onDevice: return "On device"
        case .manage: return "Manage"
        case .routing: return "Routing"
        }
    }

    var tint: Color {
        switch self {
        case .connected, .onDevice, .routing: return Theme.ok
        case .addKey, .manage: return .secondary
        case .unavailable: return .orange
        }
    }

    @MainActor
    static func resolve(providerID: String, engine: AgentEngine) -> ModelPickerConnectionState {
        switch ProviderSetupStateResolver.resolve(providerID: providerID, engine: engine) {
        case .connected:
            return providerID == ProviderID.custom ? .manage : (
                ProviderID.isApple(providerID) && providerID == ProviderID.appleOnDevice
                ? .onDevice : .connected
            )
        case .notConfigured: return .addKey
        case .validating: return .addKey
        case .invalidCredential: return .unavailable("Invalid credential")
        case .unavailable(let reason): return .unavailable(reason)
        }
    }
}
