import Foundation

/// Builds routing candidates from the versioned model catalog.
/// Live provider model lists are availability signals only — not capability proof.
enum CandidateCatalogBuilder {
    /// Synchronous snapshot used by the routing engine (updated when catalog mutates).
    private static let lock = NSLock()
    private static var _snapshot: ModelCatalogDocument = ModelCatalogStore.embeddedBaseline()

    static func replaceSnapshot(_ document: ModelCatalogDocument) {
        lock.lock()
        _snapshot = document
        lock.unlock()
    }

    static func snapshot() -> ModelCatalogDocument {
        lock.lock()
        defer { lock.unlock() }
        return _snapshot
    }

    static func bootstrapFromBundledIfNeeded() {
        if let bundled = loadBundledSync() {
            replaceSnapshot(bundled)
        }
    }

    static func candidates(
        connected: Set<String>,
        customConfigured: Bool,
        toolsEnabled: Bool
    ) -> [RoutingCandidate] {
        let doc = snapshot()
        return doc.models.compactMap { entry -> RoutingCandidate? in
            guard entry.lifecycle != "retired" else { return nil }
            guard connected.contains(entry.providerID) else { return nil }
            if entry.providerID == "custom", !customConfigured { return nil }

            var caps = Set(entry.capabilities.compactMap { RouteCapability(rawValue: $0) })
            caps.insert(.text)
            caps.insert(.streaming)
            if !toolsEnabled {
                caps.remove(.tools)
            }
            return RoutingCandidate(
                providerID: entry.providerID,
                modelID: entry.modelID,
                capabilities: caps,
                isPrivatePath: entry.isPrivatePath,
                quality: entry.quality,
                coding: entry.coding,
                speed: entry.speed,
                economy: entry.economy,
                planning: entry.planning
            )
        }
    }

    private static func loadBundledSync() -> ModelCatalogDocument? {
        guard let url = Bundle.main.url(forResource: "SmartRouteCatalog", withExtension: "json"),
              let data = try? Data(contentsOf: url) else {
            return nil
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(ModelCatalogDocument.self, from: data)
    }
}
