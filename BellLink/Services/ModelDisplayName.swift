import Foundation

enum ModelDisplayName {
    /// Human-friendly label for toolbar / history. Raw ID stays for a11y and picker details.
    static func friendly(_ modelID: String) -> String {
        let id = modelID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty else { return "Model" }

        let known: [String: String] = [
            "openrouter/free": "Free Models Router",
            "LongCat-2.0": "LongCat 2.0",
            "claude-sonnet-4-6": "Claude Sonnet 4.6",
            "claude-opus-4-6": "Claude Opus 4.6",
            "claude-opus-4-8": "Claude Opus 4.8",
            "claude-haiku-4-5": "Claude Haiku 4.5",
            "gpt-4o-mini": "GPT-4o mini",
            "gpt-4o": "GPT-4o",
            "gpt-5.5": "GPT-5.5",
            "gpt-5.4": "GPT-5.4",
            "gpt-4.1-nano": "GPT-4.1 Nano",
            "o4-mini": "o4 mini",
            "gemini-2.5-pro": "Gemini 2.5 Pro",
            "gemini-2.5-flash": "Gemini 2.5 Flash",
            "gemini-3.5-flash": "Gemini 3.5 Flash",
            "gemini-3.1-pro-preview": "Gemini 3.1 Pro",
            "grok-4.5": "Grok 4.5",
            "grok-4.5-latest": "Grok 4.5",
            "grok-4": "Grok 4",
            "grok-3": "Grok 3",
            "grok-3-mini": "Grok 3 Mini",
            "deepseek-chat": "DeepSeek Chat",
            "deepseek-reasoner": "DeepSeek Reasoner",
            "deepseek-v4-flash": "DeepSeek V4 Flash",
            "deepseek-v4-pro": "DeepSeek V4 Pro",
            "qwen3-coder-plus": "Qwen3 Coder Plus",
            "qwen3-coder-next": "Qwen3 Coder Next",
            "qwen3.8-max-preview": "Qwen3.8 Max",
            "qwen3.7-plus": "Qwen3.7 Plus",
            "qwen3.6-plus": "Qwen3.6 Plus",
            "qwen3.5-plus": "Qwen3.5 Plus",
            "kimi-for-coding": "Kimi for Coding",
            "kimi-for-coding-highspeed": "Kimi Coding Highspeed",
            "k3": "Kimi K3",
            // Apple Private Cloud reasoning levels (model ID == effort).
            "Automatic": "Automatic",
            "Light": "Light",
            "Moderate": "Moderate",
            "Deep": "Deep",
        ]
        if let mapped = known[id] { return mapped }

        var text = id
        for prefix in ["openai/", "anthropic/", "google/", "x-ai/", "qwen/", "meta-llama/"] {
            if text.lowercased().hasPrefix(prefix) {
                text = String(text.dropFirst(prefix.count))
            }
        }

        text = text.replacingOccurrences(of: "-preview", with: "")
        text = text.replacingOccurrences(of: "-latest", with: "")
        // Normalize dotted version tokens: qwen3.8-max → qwen 3.8 max
        text = text.replacingOccurrences(of: #"([a-zA-Z]+)(\d+\.\d+)"#, with: "$1-$2", options: .regularExpression)
        let parts = text.split { $0 == "-" || $0 == "_" }.map(String.init)
        guard !parts.isEmpty else { return String(id.prefix(18)) }

        let titled = parts.map { part -> String in
            if part.allSatisfy(\.isNumber) || part.contains(".") { return part }
            if part.count <= 3 && part.uppercased() == part { return part }
            if ["gpt", "o1", "o3", "o4"].contains(part.lowercased()) { return part.uppercased() }
            return part.prefix(1).uppercased() + part.dropFirst().lowercased()
        }
        let joined = titled.joined(separator: " ")
        if joined.count > 22 {
            return String(joined.prefix(20)).trimmingCharacters(in: .whitespaces) + "…"
        }
        return joined
    }

    /// Compact toolbar label — drops trailing version tokens when possible.
    static func shortFriendly(_ modelID: String) -> String {
        var label = friendly(modelID)
        // "Claude Sonnet 4.6" → "Claude Sonnet"
        if let range = label.range(of: #"\s+\d+(\.\d+)*$"#, options: .regularExpression) {
            label = String(label[..<range.lowerBound])
        }
        // Toolbar prefers family: "Claude Sonnet" → "Sonnet" (full ID stays in a11y).
        if let range = label.range(of: #"^Claude\s+"#, options: [.regularExpression, .caseInsensitive]) {
            let family = String(label[range.upperBound...]).trimmingCharacters(in: .whitespaces)
            if !family.isEmpty { label = family }
        }
        // Still long: drop embedded versions — "Gemini 2.5 Flash" → "Gemini Flash"
        if label.count > 14 {
            let stripped = label.replacingOccurrences(
                of: #"\s+\d+(\.\d+)*"#,
                with: "",
                options: .regularExpression
            ).trimmingCharacters(in: .whitespacesAndNewlines)
            if !stripped.isEmpty { label = stripped }
        }
        if label.count <= 14 { return label }
        return truncateAtWordBoundary(label, limit: 14)
    }

    /// Prefer a whole-word fit over mid-word ellipsis in the header pill.
    private static func truncateAtWordBoundary(_ text: String, limit: Int) -> String {
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        var result = ""
        for word in words {
            let next = result.isEmpty ? word : result + " " + word
            if next.count > limit { break }
            result = next
        }
        if result.isEmpty {
            return String(text.prefix(max(1, limit - 1))).trimmingCharacters(in: .whitespaces) + "…"
        }
        return result.count < text.count ? result : text
    }
}
