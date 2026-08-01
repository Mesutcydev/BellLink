import Foundation
import CryptoKit

/// Versioned routing priors. Live provider discovery is availability evidence only.
struct ModelCatalogDocument: Codable, Sendable, Equatable {
    let schemaVersion: Int
    let dataVersion: String
    let updatedAt: Date
    let models: [CatalogModelEntry]
}

struct CatalogModelEntry: Codable, Sendable, Equatable, Identifiable {
    var id: String { "\(providerID)|\(modelID)" }
    let providerID: String
    let modelID: String
    let lifecycle: String // active / deprecated / retired
    let capabilities: [String]
    let isPrivatePath: Bool
    let quality: Int
    let coding: Int
    let speed: Int
    let economy: Int
    let planning: Int
    let pricingNote: String?
}

enum ModelCatalogSource: String, Sendable {
    case bundled
    case appliedUpdate
    case rolledBack
}

/// Loads bundled catalog, optional signed updates, and supports rollback.
actor ModelCatalogStore {
    static let shared = ModelCatalogStore()

    static let schemaVersion = 1
    private let bundledName = "SmartRouteCatalog"
    private let updateFileName = "SmartRouteCatalog.update.json"
    private let previousFileName = "SmartRouteCatalog.previous.json"
    private let hmacKeyLabel = "BellLinkSmartRouteCatalogV1"

    private var document: ModelCatalogDocument
    private(set) var source: ModelCatalogSource = .bundled

    init() {
        document = Self.loadBundled() ?? Self.embeddedBaseline()
    }

    func current() -> ModelCatalogDocument { document }

    func currentSource() -> ModelCatalogSource { source }

    func entries(connected: Set<String>, customConfigured: Bool) -> [CatalogModelEntry] {
        document.models.filter { entry in
            guard entry.lifecycle != "retired" else { return false }
            guard connected.contains(entry.providerID) else { return false }
            if entry.providerID == "custom" { return customConfigured }
            return true
        }
    }

    /// Apply a signed update payload. Invalid signature or schema → no change.
    @discardableResult
    func applySignedUpdate(_ data: Data) -> Bool {
        guard let verified = verifyAndDecode(data),
              verified.schemaVersion == Self.schemaVersion else {
            return false
        }
        persistPrevious(document)
        document = verified
        source = .appliedUpdate
        try? writeUpdate(verified)
        return true
    }

    @discardableResult
    func rollbackToPrevious() -> Bool {
        guard let previous = loadPrevious() else { return false }
        document = previous
        source = .rolledBack
        try? FileManager.default.removeItem(at: updateURL)
        return true
    }

    func resetToBundled() {
        document = Self.loadBundled() ?? Self.embeddedBaseline()
        source = .bundled
        try? FileManager.default.removeItem(at: updateURL)
        try? FileManager.default.removeItem(at: previousURL)
    }

    // MARK: - Signing

    /// Envelope: `{ "payload": <base64 JSON>, "signature": <base64 HMAC> }`
    private func verifyAndDecode(_ data: Data) -> ModelCatalogDocument? {
        struct Envelope: Codable {
            let payload: String
            let signature: String
        }
        guard let envelope = try? JSONDecoder().decode(Envelope.self, from: data),
              let payloadData = Data(base64Encoded: envelope.payload),
              let signatureData = Data(base64Encoded: envelope.signature) else {
            // Allow unsigned JSON in DEBUG for local fixtures only.
            #if DEBUG
            return try? JSONDecoder().decode(ModelCatalogDocument.self, from: data)
            #else
            return nil
            #endif
        }
        let key = SymmetricKey(data: Data(hmacKeyLabel.utf8))
        let mac = HMAC<SHA256>.authenticationCode(for: payloadData, using: key)
        guard Data(mac) == signatureData else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(ModelCatalogDocument.self, from: payloadData)
    }

    static func signPayload(_ document: ModelCatalogDocument) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let payload = try encoder.encode(document)
        let key = SymmetricKey(data: Data("BellLinkSmartRouteCatalogV1".utf8))
        let mac = HMAC<SHA256>.authenticationCode(for: payload, using: key)
        let envelope: [String: String] = [
            "payload": payload.base64EncodedString(),
            "signature": Data(mac).base64EncodedString()
        ]
        return try JSONSerialization.data(withJSONObject: envelope, options: [.sortedKeys])
    }

    // MARK: - Persistence

    private var supportDir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("SmartRoute", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private var updateURL: URL { supportDir.appendingPathComponent(updateFileName) }
    private var previousURL: URL { supportDir.appendingPathComponent(previousFileName) }

    private func writeUpdate(_ doc: ModelCatalogDocument) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(doc).write(to: updateURL, options: .atomic)
    }

    private func persistPrevious(_ doc: ModelCatalogDocument) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try? encoder.encode(doc).write(to: previousURL, options: .atomic)
    }

    private func loadPrevious() -> ModelCatalogDocument? {
        guard let data = try? Data(contentsOf: previousURL) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(ModelCatalogDocument.self, from: data)
    }

    private static func loadBundled() -> ModelCatalogDocument? {
        guard let url = Bundle.main.url(forResource: "SmartRouteCatalog", withExtension: "json"),
              let data = try? Data(contentsOf: url) else {
            return nil
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(ModelCatalogDocument.self, from: data)
    }

    /// Safe baseline if bundle resource missing (tests / misconfigured target).
    static func embeddedBaseline() -> ModelCatalogDocument {
        ModelCatalogDocument(
            schemaVersion: schemaVersion,
            dataVersion: "embedded-1.0",
            updatedAt: Date(timeIntervalSince1970: 1_753_315_200),
            models: [
                .init(providerID: "anthropic", modelID: "claude-sonnet-4-6", lifecycle: "active",
                      capabilities: ["text", "streaming", "vision", "tools", "reasoning", "coding"],
                      isPrivatePath: false, quality: 10, coding: 9, speed: 5, economy: 3, planning: 10, pricingNote: nil),
                .init(providerID: "openai", modelID: "gpt-5.4", lifecycle: "active",
                      capabilities: ["text", "streaming", "vision", "tools", "reasoning", "coding"],
                      isPrivatePath: false, quality: 9, coding: 9, speed: 6, economy: 3, planning: 9, pricingNote: nil),
                .init(providerID: "gemini", modelID: "gemini-3.5-flash", lifecycle: "active",
                      capabilities: ["text", "streaming", "vision", "tools", "reasoning"],
                      isPrivatePath: false, quality: 8, coding: 8, speed: 8, economy: 7, planning: 8, pricingNote: nil),
                .init(providerID: "grok", modelID: "grok-4.5", lifecycle: "active",
                      capabilities: ["text", "streaming", "vision", "tools", "coding", "reasoning"],
                      isPrivatePath: false, quality: 9, coding: 10, speed: 7, economy: 5, planning: 9, pricingNote: nil),
                .init(providerID: "deepseek", modelID: "deepseek-v4-flash", lifecycle: "active",
                      capabilities: ["text", "streaming", "tools", "coding"],
                      isPrivatePath: false, quality: 7, coding: 9, speed: 9, economy: 10, planning: 7, pricingNote: nil),
                .init(providerID: "mistral", modelID: "mistral-small-latest", lifecycle: "active",
                      capabilities: ["text", "streaming", "tools"],
                      isPrivatePath: false, quality: 7, coding: 7, speed: 8, economy: 7, planning: 7, pricingNote: nil),
                .init(providerID: "groq", modelID: "llama-3.3-70b-versatile", lifecycle: "active",
                      capabilities: ["text", "streaming", "tools"],
                      isPrivatePath: false, quality: 6, coding: 6, speed: 10, economy: 9, planning: 5, pricingNote: nil),
                .init(providerID: "openrouter", modelID: "anthropic/claude-sonnet-4", lifecycle: "active",
                      capabilities: ["text", "streaming", "vision", "tools", "reasoning"],
                      isPrivatePath: false, quality: 7, coding: 7, speed: 7, economy: 6, planning: 7, pricingNote: "Gateway — not a direct provider path"),
                .init(providerID: "qwen-code", modelID: "qwen3-coder-plus", lifecycle: "active",
                      capabilities: ["text", "streaming", "coding", "tools"],
                      isPrivatePath: false, quality: 8, coding: 10, speed: 7, economy: 8, planning: 7, pricingNote: nil),
                .init(providerID: "kimi-code", modelID: "kimi-for-coding", lifecycle: "active",
                      capabilities: ["text", "streaming", "coding", "tools"],
                      isPrivatePath: false, quality: 8, coding: 9, speed: 7, economy: 8, planning: 8, pricingNote: nil),
                .init(providerID: "opencode", modelID: "qwen2.5-coder-32b", lifecycle: "active",
                      capabilities: ["text", "streaming", "coding", "tools"],
                      isPrivatePath: false, quality: 7, coding: 9, speed: 8, economy: 10, planning: 6, pricingNote: nil),
                .init(providerID: "longcat", modelID: "LongCat-2.0", lifecycle: "active",
                      capabilities: ["text", "streaming", "tools", "reasoning", "coding"],
                      isPrivatePath: false, quality: 9, coding: 9, speed: 7, economy: 8, planning: 9, pricingNote: nil),
                .init(providerID: "custom", modelID: "local-model", lifecycle: "active",
                      capabilities: ["text", "streaming", "localExecution", "customEndpoint", "coding", "tools"],
                      isPrivatePath: true, quality: 7, coding: 8, speed: 8, economy: 10, planning: 6, pricingNote: "User endpoint")
            ]
        )
    }
}
