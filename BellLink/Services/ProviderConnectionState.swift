import Foundation

/// Connection state for a single provider — UI derives trailing status from this only.
enum ProviderSetupState: Equatable {
    case notConfigured
    case validating
    case connected
    case invalidCredential
    case unavailable(String)

    var accessibilityLabel: String {
        switch self {
        case .notConfigured: return "Not configured"
        case .validating: return "Validating"
        case .connected: return "Connected"
        case .invalidCredential: return "Invalid credential"
        case .unavailable(let reason): return reason
        }
    }
}

/// Smart Route readiness — never invent “ready” when zero providers are connected.
enum SmartRouteReadiness: Equatable {
    case disabled
    case noConnectedProviders
    case ready(providerCount: Int)
    case temporarilyUnavailable

    var label: String {
        switch self {
        case .disabled: return "Off"
        case .noConnectedProviders: return "No providers connected"
        case .ready(let count):
            return count == 1 ? "1 provider available" : "\(count) providers available"
        case .temporarilyUnavailable: return "Unavailable"
        }
    }

    /// Green / success tint only when actually ready.
    var isReady: Bool {
        if case .ready = self { return true }
        return false
    }

    @MainActor
    static func resolve(engine: AgentEngine) -> SmartRouteReadiness {
        guard engine.smartRoutingEnabled else { return .disabled }
        let connected = engine.availableProviders.filter {
            $0.id != ProviderID.custom && engine.isProviderReady($0.id)
        }.count
        if connected == 0 { return .noConnectedProviders }
        return .ready(providerCount: connected)
    }
}

enum ProviderSetupStateResolver {
    @MainActor
    static func resolve(providerID: String, engine: AgentEngine) -> ProviderSetupState {
        if ProviderID.isApple(providerID) {
            if providerID == ProviderID.appleOnDevice {
                #if APPLE_FM
                return AppleModels.onDeviceAvailable
                    ? .connected
                    : .unavailable(AppleModels.onDeviceStatus)
                #else
                return .unavailable("Unavailable")
                #endif
            }
            #if APPLE_FM
            if providerID == ProviderID.applePCC {
                return AppleModels.privateCloudAvailable
                    ? .connected
                    : .unavailable(AppleModels.privateCloudStatus)
            }
            #endif
            return .connected
        }
        if engine.isProviderReady(providerID) {
            return .connected
        }
        return .notConfigured
    }
}
