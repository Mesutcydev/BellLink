import Foundation

struct RecentModel: Identifiable, Equatable {
    var id: String { "\(providerID)|\(modelID)" }
    let providerID: String
    let modelID: String
}

/// Local recent model selections for the picker (on-device only).
@MainActor
final class ModelRecentsStore: ObservableObject {
    static let shared = ModelRecentsStore()

    private let key = "modelRecents.v1"
    private let limit = 8

    @Published private(set) var recent: [RecentModel] = []

    private init() {
        reload()
    }

    func record(providerID: String, modelID: String) {
        var next = recent.filter { !($0.providerID == providerID && $0.modelID == modelID) }
        next.insert(RecentModel(providerID: providerID, modelID: modelID), at: 0)
        if next.count > limit { next = Array(next.prefix(limit)) }
        recent = next
        let payload = next.map { ["p": $0.providerID, "m": $0.modelID] }
        UserDefaults.standard.set(payload, forKey: key)
    }

    private func reload() {
        guard let payload = UserDefaults.standard.array(forKey: key) as? [[String: String]] else {
            recent = []
            return
        }
        recent = payload.compactMap { row in
            guard let p = row["p"], let m = row["m"] else { return nil }
            return RecentModel(providerID: p, modelID: m)
        }
    }
}
