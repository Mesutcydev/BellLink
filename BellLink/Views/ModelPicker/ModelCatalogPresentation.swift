import Foundation

/// Compact picker presentation — verified catalog data only.
enum ModelCatalogPresentation {
    static func shortDescription(
        providerID: String,
        modelID: String,
        caps: ModelCapabilities
    ) -> String {
        if providerID == ProviderID.applePCC {
            switch modelID.lowercased() {
            case "automatic": return "Framework default reasoning"
            case "light": return "Faster, lighter reasoning"
            case "moderate": return "Balanced reasoning"
            case "deep": return "Maximum reasoning depth"
            default: return "Reasoning level"
            }
        }

        let known: [String: String] = [
            "openrouter/free": "Free automatic model routing",
            "LongCat-2.0": "Agentic reasoning and coding",
            "claude-sonnet-4-6": "Balanced for general work",
            "claude-opus-4-8": "Highest-capability Claude here",
            "claude-haiku-4-5": "Lightweight and responsive",
            "gpt-5.5": "Advanced reasoning and tools",
            "gpt-5.4": "Advanced reasoning and tools",
            "o4-mini": "Compact reasoning model",
            "gpt-4.1-nano": "Fast, lightweight responses",
            "gemini-3.5-flash": "Fast multimodal responses",
            "gemini-3.1-pro-preview": "Higher-capacity Gemini preview",
            "gemini-2.5-pro": "Higher-capacity multimodal",
            "gemini-2.5-flash": "Fast multimodal responses",
            "deepseek-v4-flash": "Fast text model",
            "deepseek-v4-pro": "Higher-capacity DeepSeek",
            "qwen3-coder-plus": "Coding-focused Qwen",
            "qwen3-coder-next": "Coding-focused Qwen",
            "kimi-for-coding": "Coding-focused Kimi",
            "kimi-for-coding-highspeed": "Faster coding-focused Kimi",
        ]
        if let mapped = known[modelID] { return mapped }

        let id = modelID.lowercased()
        if isCodingModel(modelID, providerID: providerID) { return "Coding-focused model" }
        if isReasoningModel(id) { return "Reasoning-focused model" }
        if isFastModel(id) { return "Fast, lightweight responses" }
        if id.contains("preview") { return "Preview model" }
        if caps.supportsImageInput { return "General-purpose multimodal" }
        return "General-purpose model"
    }

    /// Capability badges for the row (ordered, capped).
    static func badges(
        providerID: String,
        modelID: String,
        caps: ModelCapabilities
    ) -> [ModelCapability] {
        var result: [ModelCapability] = []
        let id = modelID.lowercased()

        if isFastModel(id) { result.append(.fast) }
        if isReasoningModel(id) || caps.supportsReasoningSummary || providerID == ProviderID.longCat {
            result.append(.reasoning)
        }
        if isCodingModel(modelID, providerID: providerID) { result.append(.coding) }
        if caps.supportsImageInput { result.append(.vision) }
        if caps.supportsTools { result.append(.tools) }
        if id.contains("preview") { result.append(.preview) }
        if ProviderID.isApple(providerID) {
            result.append(providerID == ProviderID.appleOnDevice ? .onDevice : .local)
        }

        // Deduplicate while preserving order.
        var seen = Set<ModelCapability>()
        return result.filter { seen.insert($0).inserted }.prefix(4).map { $0 }
    }

    static func matchesCapabilityFilter(
        _ filter: ModelCapabilityFilter,
        providerID: String,
        modelID: String,
        caps: ModelCapabilities,
        providerReady: Bool
    ) -> Bool {
        switch filter {
        case .all:
            return true
        case .connected:
            return providerReady || providerID == ProviderID.custom || ProviderID.isApple(providerID)
        case .fast:
            return badges(providerID: providerID, modelID: modelID, caps: caps).contains(.fast)
        case .reasoning:
            return badges(providerID: providerID, modelID: modelID, caps: caps).contains(.reasoning)
        case .coding:
            return badges(providerID: providerID, modelID: modelID, caps: caps).contains(.coding)
        case .vision:
            return caps.supportsImageInput
        }
    }

    static func accessibilitySummary(
        modelName: String,
        description: String,
        badges: [ModelCapability],
        selected: Bool,
        needsSetup: Bool,
        unavailable: Bool
    ) -> String {
        var parts = [modelName, description]
        if !badges.isEmpty {
            let labels = badges.map(\.label)
            if labels.count == 1 {
                parts.append(labels[0])
            } else if labels.count == 2 {
                parts.append("\(labels[0]) and \(labels[1])")
            } else {
                parts.append(labels.dropLast().joined(separator: ", ") + ", and \(labels.last!)")
            }
        }
        if selected { parts.append("Selected") }
        if needsSetup { parts.append("Requires API key") }
        if unavailable { parts.append("Unavailable") }
        return parts.joined(separator: ". ") + "."
    }

    // MARK: - Shared heuristics

    static func isReasoningModel(_ id: String) -> Bool {
        let lower = id.lowercased()
        if lower.contains("reasoner") || lower.contains("reasoning") { return true }
        if lower.hasPrefix("o1") || lower.hasPrefix("o3") || lower.hasPrefix("o4") { return true }
        if ["automatic", "light", "moderate", "deep"].contains(lower) { return true }
        return false
    }

    static func isFastModel(_ id: String) -> Bool {
        let lower = id.lowercased()
        return lower.contains("flash")
            || lower.contains("mini")
            || lower.contains("nano")
            || lower.contains("instant")
            || lower.contains("small")
            || lower.contains("haiku")
            || lower.contains("highspeed")
    }

    static func isCodingModel(_ modelID: String, providerID: String) -> Bool {
        if providerID == ProviderID.qwenCode
            || providerID == ProviderID.kimiCode
            || providerID == ProviderID.opencode
            || providerID == ProviderID.longCat {
            return true
        }
        let id = modelID.lowercased()
        return id.contains("coder") || id.contains("code") || id.contains("coding")
    }
}

enum ModelCapabilityFilter: String, CaseIterable, Identifiable {
    case all, connected, fast, reasoning, coding, vision

    var id: String { rawValue }

    var label: String {
        switch self {
        case .all: return "All"
        case .connected: return "Connected"
        case .fast: return "Fast"
        case .reasoning: return "Reasoning"
        case .coding: return "Coding"
        case .vision: return "Vision"
        }
    }
}
