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
        // This is a safety window, not a user-facing latency target. Ten
        // seconds is too short for cold starts, provider queues, and models
        // that emit hidden reasoning before their first visible token.
        case "groq": baseline = 20
        case "deepseek", "mistral", "gemini": baseline = 30
        case "custom": baseline = 30
        default: baseline = 30
        }
        guard list.count >= 3 else { return baseline }
        let sorted = list.sorted()
        let p75 = sorted[Int(Double(sorted.count - 1) * 0.75)]
        return min(90, max(baseline, p75 * 1.75))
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
    private(set) var lastProgressAt = Date()

    func reset() {
        hasMeaningfulContent = false
        requestStartedAt = Date()
        firstMeaningfulAt = nil
        lastProgressAt = requestStartedAt
    }

    func observeText(_ partial: String) {
        let trimmed = partial.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        lastProgressAt = Date()
        guard !hasMeaningfulContent else { return }
        hasMeaningfulContent = true
        firstMeaningfulAt = Date()
    }

    func markProgress() {
        // Reasoning and tool-call deltas are real provider progress even though
        // they do not produce visible assistant text yet.
        lastProgressAt = Date()
    }

    func ttftIfAvailable() -> TimeInterval? {
        guard let first = firstMeaningfulAt else { return nil }
        return first.timeIntervalSince(requestStartedAt)
    }
}
