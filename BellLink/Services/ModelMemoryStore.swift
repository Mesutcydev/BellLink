import Foundation
import OSLog

/// Short persistent notes injected into the system prompt for a specific provider+model.
@MainActor
final class ModelMemoryStore: ObservableObject {
    static let shared = ModelMemoryStore()

    static let maxCharacters = 2_000

    @Published private(set) var revision = 0

    private let log = Logger(subsystem: "uk.mesut.ApiChatLite", category: "ModelMemory")
    private var cache: [String: String] = [:]

    private var fileURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ApiChatLite_ModelMemory.json")
    }

    private init() {
        load()
    }

    static func key(providerID: String, modelID: String) -> String {
        "\(providerID)::\(modelID)"
    }

    func memory(providerID: String, modelID: String) -> String {
        cache[Self.key(providerID: providerID, modelID: modelID)] ?? ""
    }

    @discardableResult
    func setMemory(_ text: String, providerID: String, modelID: String) -> Bool {
        let trimmed = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maxCharacters))
        let key = Self.key(providerID: providerID, modelID: modelID)
        if trimmed.isEmpty {
            cache.removeValue(forKey: key)
        } else {
            cache[key] = trimmed
        }
        let ok = persist()
        if ok { revision += 1 }
        return ok
    }

    func hasMemory(providerID: String, modelID: String) -> Bool {
        !(cache[Self.key(providerID: providerID, modelID: modelID)] ?? "").isEmpty
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([String: String].self, from: data)
        else { return }
        cache = decoded
    }

    private func persist() -> Bool {
        do {
            let data = try JSONEncoder().encode(cache)
            try data.write(to: fileURL, options: .atomic)
            try? FileManager.default.setAttributes(
                [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                ofItemAtPath: fileURL.path
            )
            return true
        } catch {
            log.error("persist failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }
}
