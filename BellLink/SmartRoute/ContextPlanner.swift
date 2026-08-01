import Foundation

enum ContextRoutingStrategy: String, Codable, Sendable, Equatable {
    case fullConversation
    case recentMessages
    case summaryPlusRecent
    case attachmentExcerpts
    case newBranch

    var userLabel: String {
        switch self {
        case .fullConversation: return "Full conversation"
        case .recentMessages: return "Recent messages"
        case .summaryPlusRecent: return "Summary + recent"
        case .attachmentExcerpts: return "Attachment excerpts"
        case .newBranch: return "Fresh branch context"
        }
    }
}

struct ContextPlan: Sendable, Equatable {
    let strategy: ContextRoutingStrategy
    let recentMessageLimit: Int?
    let estimatedTokensBefore: Int
    let estimatedTokensAfter: Int
    let note: String
}

/// Decides how much conversation history to send. Does not drop system/tool state silently.
struct ContextPlanner: Sendable {
    func plan(
        history: [LLMMessage],
        profile: RoutingRequestProfile,
        hasImages: Bool
    ) -> ContextPlan {
        let estimate = estimateTokens(history)
        let systemCount = history.filter { $0.role == "system" }.count
        let nonSystem = history.filter { $0.role != "system" }

        if hasImages || profile.requiresVision {
            return ContextPlan(
                strategy: .attachmentExcerpts,
                recentMessageLimit: min(12, max(4, nonSystem.count)),
                estimatedTokensBefore: estimate,
                estimatedTokensAfter: min(estimate, 6_000),
                note: "Keep recent turns and image-bearing messages for visual analysis"
            )
        }

        if estimate > 24_000 {
            return ContextPlan(
                strategy: .summaryPlusRecent,
                recentMessageLimit: 10,
                estimatedTokensBefore: estimate,
                estimatedTokensAfter: min(estimate, 8_000),
                note: "Long chat — compress earlier turns; preserve system and tool state"
            )
        }

        if estimate > 8_000 || nonSystem.count > 24 {
            return ContextPlan(
                strategy: .recentMessages,
                recentMessageLimit: 16,
                estimatedTokensBefore: estimate,
                estimatedTokensAfter: min(estimate, 6_000),
                note: "Send recent turns only to stay within a comfortable context budget"
            )
        }

        if profile.primaryTask == .casualChat, nonSystem.count <= 2, systemCount <= 1 {
            return ContextPlan(
                strategy: .fullConversation,
                recentMessageLimit: nil,
                estimatedTokensBefore: estimate,
                estimatedTokensAfter: estimate,
                note: "Short conversation — send full history"
            )
        }

        return ContextPlan(
            strategy: .fullConversation,
            recentMessageLimit: nil,
            estimatedTokensBefore: estimate,
            estimatedTokensAfter: estimate,
            note: "Full conversation fits comfortably"
        )
    }

    /// Apply plan to provider history. Always keeps system messages and trailing tool pairs.
    func apply(plan: ContextPlan, to history: [LLMMessage]) -> [LLMMessage] {
        switch plan.strategy {
        case .fullConversation, .newBranch, .attachmentExcerpts:
            if plan.strategy == .newBranch {
                let system = history.filter { $0.role == "system" }
                let lastUser = history.last(where: { $0.role == "user" }).map { [$0] } ?? []
                return system + lastUser
            }
            if let limit = plan.recentMessageLimit {
                return trimKeepingSystemAndTools(history, recentLimit: limit)
            }
            return history
        case .recentMessages, .summaryPlusRecent:
            let limit = plan.recentMessageLimit ?? 16
            var trimmed = trimKeepingSystemAndTools(history, recentLimit: limit)
            if plan.strategy == .summaryPlusRecent {
                let summary = LLMMessage.system(
                    "[Bell Link context summary] Earlier turns were compressed to fit the context window. Unresolved user requirements and tool state in recent messages remain authoritative."
                )
                // Insert summary after existing system prompts.
                if let idx = trimmed.lastIndex(where: { $0.role == "system" }) {
                    trimmed.insert(summary, at: idx + 1)
                } else {
                    trimmed.insert(summary, at: 0)
                }
            }
            return trimmed
        }
    }

    private func trimKeepingSystemAndTools(_ history: [LLMMessage], recentLimit: Int) -> [LLMMessage] {
        let system = history.filter { $0.role == "system" }
        let rest = history.filter { $0.role != "system" }
        guard rest.count > recentLimit else { return history }
        var kept = Array(rest.suffix(recentLimit))
        // If we start mid tool-result, walk back to include the assistant tool call.
        while let first = kept.first, first.role == "tool", kept.count < rest.count {
            let idx = rest.count - kept.count - 1
            guard idx >= 0 else { break }
            kept.insert(rest[idx], at: 0)
        }
        return system + kept
    }

    private func estimateTokens(_ history: [LLMMessage]) -> Int {
        history.reduce(0) { partial, message in
            partial + max((message.content?.count ?? 0) / 4, 4)
        }
    }
}
