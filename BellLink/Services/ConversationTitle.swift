import Foundation

enum ConversationTitle {
    static let emptyPlaceholder = "New Conversation"

    /// Builds a compact conversation title from the first user message.
    /// Avoids mid-word cuts, trailing stop-words, and incomplete fragments.
    static func make(from text: String, limit: Int = 44) -> String {
        let cleaned = text
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return emptyPlaceholder }

        // Prefer the first complete sentence when short enough.
        if let sentence = firstSentence(cleaned), sentence.count <= limit {
            return polish(sentence)
        }

        guard cleaned.count > limit else { return polish(cleaned) }

        let prefix = String(cleaned.prefix(limit))
        var candidate: String
        if let lastSpace = prefix.lastIndex(of: " "), lastSpace > prefix.startIndex {
            candidate = String(prefix[..<lastSpace]).trimmingCharacters(in: .whitespaces)
        } else {
            candidate = prefix.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        candidate = stripWeakTrailers(candidate)
        candidate = polish(candidate)
        return candidate.isEmpty ? emptyPlaceholder : candidate
    }

    /// Cleans a model-produced title into something safe for the nav bar and history list.
    static func sanitizeLLMTitle(_ raw: String) -> String {
        var text = raw
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        text = text.trimmingCharacters(in: CharacterSet(charactersIn: "\"'`“”‘’"))
        if text.lowercased().hasPrefix("title:") {
            text = String(text.dropFirst(6)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        text = polish(text)
        guard !text.isEmpty else { return "" }
        return make(from: text, limit: 42)
    }

    private static func firstSentence(_ text: String) -> String? {
        let separators = CharacterSet(charactersIn: ".?!")
        guard let idx = text.unicodeScalars.firstIndex(where: { separators.contains($0) }) else {
            return nil
        }
        let end = text.index(after: idx)
        let sentence = String(text[..<end]).trimmingCharacters(in: .whitespacesAndNewlines)
        return sentence.isEmpty ? nil : sentence
    }

    private static let weakTrailers: Set<String> = [
        "a", "an", "the", "to", "of", "for", "and", "or", "but", "with", "from", "in", "on",
        "are", "is", "am", "was", "were", "be", "been",
        "you", "i", "we", "my", "your", "our",
        "which", "what", "how", "who", "when", "where", "why",
        "do", "does", "did", "can", "will", "would", "should", "could",
        "me", "it", "this", "that", "these", "those"
    ]

    private static func stripWeakTrailers(_ text: String) -> String {
        var words = text.split(separator: " ").map(String.init)
        while let last = words.last {
            let token = last.lowercased().trimmingCharacters(in: .punctuationCharacters)
            if weakTrailers.contains(token) {
                words.removeLast()
            } else {
                break
            }
        }
        return words.joined(separator: " ")
    }

    private static func polish(_ text: String) -> String {
        var result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // Drop dangling connectors / incomplete punctuation tails.
        while let last = result.last, ",:;/-—–".contains(last) {
            result.removeLast()
            result = result.trimmingCharacters(in: .whitespaces)
        }
        result = result.trimmingCharacters(in: CharacterSet(charactersIn: "…"))
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
