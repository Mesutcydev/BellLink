import Foundation

struct RequestAnalyzer: Sendable {
    func analyze(_ input: RoutingInput) -> RoutingRequestProfile {
        let prompt = input.prompt
        let lower = prompt.lowercased()
        var required: Set<RouteCapability> = [.text, .streaming]
        var preferred: Set<RouteCapability> = []
        var task: RoutingTask = .casualChat
        var confidence = 0.55

        if input.hasImages {
            required.insert(.vision)
            task = .visualAnalysis
            confidence = 0.9
        }

        let codingSignals = ["swift", "func ", "class ", "error:", "stack trace", "compile", "xcode", "python", "bug", "debug", "```"]
        if codingSignals.contains(where: lower.contains) {
            preferred.insert(.coding)
            // Keep vision as primary when images are present (multi-label).
            if !input.hasImages {
                task = lower.contains("debug") || lower.contains("error") ? .debugging : .coding
            }
            confidence = max(confidence, 0.75)
        }

        if lower.contains("translate") || lower.contains("traduis") || lower.contains("übersetz") {
            task = .translation
            confidence = max(confidence, 0.8)
        }

        if lower.contains("summarize") || lower.contains("summary") || lower.contains("tl;dr") {
            task = .summarization
            confidence = max(confidence, 0.75)
        }

        let reasoningSignals = ["architecture", "design", "prove", "derive", "step by step", "why does", "analyze"]
        if reasoningSignals.contains(where: lower.contains) {
            if task == .casualChat { task = .deepReasoning }
            preferred.insert(.reasoning)
            confidence = max(confidence, 0.7)
        }

        if lower.contains("http://") || lower.contains("https://") || lower.contains("latest") || lower.contains("today") {
            task = task == .casualChat ? .research : task
            preferred.insert(.tools)
        }

        if input.toolsEnabled && (lower.contains("search") || lower.contains("fetch") || lower.contains("calculate")) {
            required.insert(.tools)
        }

        let tokens = max(prompt.count / 4, 32)
        if tokens > 8_000 {
            preferred.insert(.longContext)
        }

        let sensitivity: ContentSensitivity = input.policy.mode == .privateMode ? .elevated : .normal

        return RoutingRequestProfile(
            primaryTask: task,
            requiredCapabilities: required,
            preferredCapabilities: preferred,
            estimatedInputTokens: tokens,
            requiresTools: required.contains(.tools),
            requiresVision: required.contains(.vision),
            sensitivity: sensitivity,
            confidence: confidence
        )
    }

    func responseStrategy(for profile: RoutingRequestProfile) -> ResponseStrategy {
        if profile.requiresVision { return .attachmentAnalysis }
        if profile.requiresTools { return .toolCall }
        if profile.primaryTask == .deepReasoning { return .deepReasoning }
        return .directAnswer
    }
}
