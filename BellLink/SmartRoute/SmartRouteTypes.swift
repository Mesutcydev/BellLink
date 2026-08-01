import Foundation

// MARK: - Modes (user-facing Smart Route)

/// Primary Smart Route modes. `coding` is a specialist preset.
enum SmartRouteMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case balanced
    case best
    case fast
    case budget
    case privateMode = "private"
    case coding

    var id: String { rawValue }

    var title: String {
        switch self {
        case .balanced: return "Balanced"
        case .best: return "Best"
        case .fast: return "Fast"
        case .budget: return "Budget"
        case .privateMode: return "Private"
        case .coding: return "Coding"
        }
    }

    var composerLabel: String {
        switch self {
        case .balanced: return "Smart"
        case .best: return "Smart · Best"
        case .fast: return "Smart · Fast"
        case .budget: return "Smart · Budget"
        case .privateMode: return "Smart · Private"
        case .coding: return "Smart · Coding"
        }
    }

    var detail: String {
        switch self {
        case .balanced: return "Strong quality, responsive streaming, reasonable cost"
        case .best: return "Strongest valid route within your limits"
        case .fast: return "Low time-to-first-token with sufficient quality"
        case .budget: return "Lower cost while meeting a quality floor"
        case .privateMode: return "Prefer local/custom, then approved direct providers"
        case .coding: return "Optimize for software development"
        }
    }

    /// Bridge to existing `RoutingStrategy` storage.
    var asRoutingStrategy: RoutingStrategy {
        switch self {
        case .balanced: return .balanced
        case .best: return .highestQuality
        case .fast: return .fastest
        case .budget: return .lowestCost
        case .privateMode: return .privateFirst
        case .coding: return .coding
        }
    }

    static func from(strategy: RoutingStrategy) -> SmartRouteMode {
        switch strategy {
        case .balanced: return .balanced
        case .highestQuality: return .best
        case .fastest: return .fast
        case .lowestCost: return .budget
        case .privateFirst: return .privateMode
        case .coding: return .coding
        }
    }
}

// MARK: - Capabilities & strategies

enum RouteCapability: String, Codable, Hashable, Sendable, CaseIterable {
    case text
    case vision
    case tools
    case streaming
    case reasoning
    case coding
    case longContext
    case structuredOutput
    case localExecution
    case customEndpoint
}

enum ResponseStrategy: String, Codable, Sendable, Equatable {
    case directAnswer
    case clarify
    case toolCall
    case attachmentAnalysis
    case structuredOutput
    case deepReasoning
    case agentWorkflow
    case localProcessing
    case safeRefusal
}

enum RoutingTask: String, Codable, Sendable, Equatable, CaseIterable {
    case casualChat
    case coding
    case debugging
    case writing
    case translation
    case summarization
    case deepReasoning
    case visualAnalysis
    case research
    case unknown

    var userLabel: String {
        switch self {
        case .casualChat: return "Casual chat"
        case .coding: return "Coding"
        case .debugging: return "Debugging"
        case .writing: return "Writing"
        case .translation: return "Translation"
        case .summarization: return "Summarization"
        case .deepReasoning: return "Deep reasoning"
        case .visualAnalysis: return "Visual analysis"
        case .research: return "Research"
        case .unknown: return "General"
        }
    }
}

struct RouteTimelineStep: Equatable, Identifiable, Sendable, Codable {
    var id: String { title + detail }
    let title: String
    let detail: String
}

struct CostEstimate: Sendable, Equatable {
    let likelyUSD: Double?
    /// Estimates are never exact charges.
    let isExact: Bool
    let note: String
}

struct LatencyEstimate: Sendable, Equatable {
    let classLabel: String // Fast / Typical / Slow
    let note: String?
}

struct RoutingFallback: Sendable, Equatable, Identifiable {
    var id: String { "\(providerID)|\(modelID)" }
    let providerID: String
    let modelID: String
    let reason: String
}

struct RoutingExplanation: Sendable, Equatable {
    let summary: String
    let bullets: [String]
    let timeline: [RouteTimelineStep]
}

struct RoutingCandidateSummary: Sendable, Equatable, Identifiable {
    var id: String { "\(providerID)|\(modelID)" }
    let providerID: String
    let modelID: String
    let status: String // Selected / Capable / Excluded
    let exclusionReason: String?
}

struct RoutingDecision: Sendable, Equatable {
    let requestID: UUID
    let providerID: String
    let modelID: String
    let endpointID: String?
    let responseStrategy: ResponseStrategy
    let primaryTask: RoutingTask
    let requiredCapabilities: [RouteCapability]
    let mode: SmartRouteMode
    let estimatedCost: CostEstimate?
    let expectedLatency: LatencyEstimate?
    let fallbacks: [RoutingFallback]
    let confidence: Double
    let explanation: RoutingExplanation
    let candidateSummaries: [RoutingCandidateSummary]
    let contextPlan: ContextPlan?
    let preferenceInfluence: String?
    let policyVersion: String
    let catalogVersion: String
    let createdAt: Date

    static let policyVersion = SmartRoutePolicyManifest.policyVersion
}

struct HardFilterFailure: Sendable, Equatable {
    let providerID: String
    let modelID: String
    let reason: String
}

struct CandidateFilterResult: Sendable, Equatable {
    let eligible: [RoutingCandidate]
    let excluded: [HardFilterFailure]
}

struct RoutingCandidate: Sendable, Equatable, Identifiable {
    var id: String { "\(providerID)|\(modelID)" }
    let providerID: String
    let modelID: String
    let capabilities: Set<RouteCapability>
    let isPrivatePath: Bool
    let quality: Int
    let coding: Int
    let speed: Int
    let economy: Int
    let planning: Int
}

struct RoutingRequestProfile: Sendable, Equatable {
    let primaryTask: RoutingTask
    let requiredCapabilities: Set<RouteCapability>
    let preferredCapabilities: Set<RouteCapability>
    let estimatedInputTokens: Int
    let requiresTools: Bool
    let requiresVision: Bool
    let sensitivity: ContentSensitivity
    let confidence: Double
}

enum ContentSensitivity: String, Codable, Sendable {
    case normal
    case elevated
    case privateOnly
}

struct RoutingPolicy: Sendable, Equatable {
    var mode: SmartRouteMode
    var toolsEnabled: Bool
    var maxEstimatedCostUSD: Double?
    var allowRemoteClassifier: Bool
    var excludedProviderIDs: Set<String>
    var preferredProviderID: String?
    var preferenceExplanation: String?
}

struct RoutingInput: Sendable, Equatable {
    let prompt: String
    let hasImages: Bool
    let toolsEnabled: Bool
    let connectedProviderIDs: Set<String>
    let customEndpointConfigured: Bool
    let policy: RoutingPolicy
    /// Current conversation route — preferred when still hard-eligible (continuity).
    let currentProviderID: String?
    let currentModelID: String?
    /// When true (DEBUG shadow), engine still decides but caller does not apply the route.
    let shadowOnly: Bool

    init(
        prompt: String,
        hasImages: Bool,
        toolsEnabled: Bool,
        connectedProviderIDs: Set<String>,
        customEndpointConfigured: Bool,
        policy: RoutingPolicy,
        currentProviderID: String? = nil,
        currentModelID: String? = nil,
        shadowOnly: Bool = false
    ) {
        self.prompt = prompt
        self.hasImages = hasImages
        self.toolsEnabled = toolsEnabled
        self.connectedProviderIDs = connectedProviderIDs
        self.customEndpointConfigured = customEndpointConfigured
        self.policy = policy
        self.currentProviderID = currentProviderID
        self.currentModelID = currentModelID
        self.shadowOnly = shadowOnly
    }
}
