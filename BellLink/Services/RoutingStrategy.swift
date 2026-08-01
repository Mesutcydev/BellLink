import Foundation

/// Persisted routing profile storage (AppStorage). Maps 1:1 to `SmartRouteMode`.
enum RoutingStrategy: String, Codable, CaseIterable, Identifiable {
    case balanced
    case fastest
    case lowestCost
    case highestQuality
    case coding
    case privateFirst

    var id: String { rawValue }

    var profileName: String {
        SmartRouteMode.from(strategy: self).title
    }

    var profileDetail: String {
        SmartRouteMode.from(strategy: self).detail
    }

    var label: String { "\(profileName) — \(profileDetail)" }

    /// Migrate AppStorage values from Phase 1 strategy names.
    static func fromStored(_ raw: String) -> RoutingStrategy {
        switch raw {
        case "Budget Mode", "lowestCost": return .lowestCost
        case "Quality Mode", "highestQuality": return .highestQuality
        case "Code Mode", "coding": return .coding
        case "balanced": return .balanced
        case "fastest": return .fastest
        case "privateFirst": return .privateFirst
        default: return RoutingStrategy(rawValue: raw) ?? .balanced
        }
    }
}
