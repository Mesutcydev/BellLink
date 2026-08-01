import Foundation

struct TTFTTimeoutError: Error, LocalizedError {
    let threshold: TimeInterval
    let providerID: String
    let modelID: String

    var errorDescription: String? {
        "No response began within \(Int(threshold))s for \(providerID)"
    }
}

/// Rolling TTFT samples per provider|model. Privacy-safe (no prompt text).
actor TTFTMetricsStore {
    static let shared = TTFTMetricsStore()

    private var samples: [String: [TimeInterval]] = [:]
    private let maxSamples = 20
    private let defaultsKey = "smartRoute.ttftSamples.v1"

    init() {
        if let data = UserDefaults.standard.data(forKey: defaultsKey),
           let decoded = try? JSONDecoder().decode([String: [TimeInterval]].self, from: data) {
            samples = decoded
        }
    }

    func record(providerID: String, modelID: String, ttft: TimeInterval) {
        guard ttft > 0, ttft < 120 else { return }
        let key = "\(providerID)|\(modelID)"
        var list = samples[key] ?? []
        list.append(ttft)
        if list.count > maxSamples { list = Array(list.suffix(maxSamples)) }
        samples[key] = list
        persist()
    }

    /// Provider/model-specific threshold from rolling samples, with safe defaults.
    func threshold(providerID: String, modelID: String) -> TimeInterval {
        let key = "\(providerID)|\(modelID)"
        let list = samples[key] ?? []
        let baseline: TimeInterval
        switch providerID {
        case "groq": baseline = 4
        case "deepseek", "mistral", "gemini": baseline = 8
        case "custom": baseline = 12
        default: baseline = 10
        }
        guard list.count >= 3 else { return baseline }
        let sorted = list.sorted()
        let p75 = sorted[Int(Double(sorted.count - 1) * 0.75)]
        return min(45, max(baseline, p75 * 1.75))
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(samples) {
            UserDefaults.standard.set(data, forKey: defaultsKey)
        }
    }
}

/// Shared progress gate for racing stream vs TTFT deadline.
actor TTFTProgressGate {
    private(set) var hasMeaningfulContent = false
    private(set) var requestStartedAt = Date()
    private(set) var firstMeaningfulAt: Date?
    private let meaningfulMinChars = 8

    func reset() {
        hasMeaningfulContent = false
        requestStartedAt = Date()
        firstMeaningfulAt = nil
    }

    func observeText(_ partial: String) {
        guard !hasMeaningfulContent else { return }
        let trimmed = partial.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= meaningfulMinChars else { return }
        hasMeaningfulContent = true
        firstMeaningfulAt = Date()
    }

    func markProgress() {
        // Presence of reasoning/tool activity is recorded by refreshing the waiter externally.
    }

    func ttftIfAvailable() -> TimeInterval? {
        guard let first = firstMeaningfulAt else { return nil }
        return first.timeIntervalSince(requestStartedAt)
    }
}
