import Foundation

enum LegalDocument: String, CaseIterable, Identifiable {
    case privacy
    case terms
    case aiDisclaimer

    var id: String { rawValue }

    var title: String {
        switch self {
        case .privacy: return "Privacy Policy"
        case .terms: return "Terms of Use"
        case .aiDisclaimer: return "AI Disclaimer"
        }
    }

    var resourceName: String {
        switch self {
        case .privacy: return "Privacy"
        case .terms: return "Terms"
        case .aiDisclaimer: return "AIDisclaimer"
        }
    }

    var body: String {
        if let url = Bundle.main.url(forResource: resourceName, withExtension: "md", subdirectory: "Legal")
            ?? Bundle.main.url(forResource: resourceName, withExtension: "md"),
           let text = try? String(contentsOf: url, encoding: .utf8) {
            return text
        }
        return "\(title) could not be loaded."
    }
}

enum LegalAcceptance {
    static let versionKey = "legalAcceptanceVersion"
    /// Bump when legal text materially changes to re-prompt acceptance.
    static let currentVersion = 2

    static var hasAcceptedCurrent: Bool {
        UserDefaults.standard.integer(forKey: versionKey) >= currentVersion
    }

    static func acceptCurrent() {
        UserDefaults.standard.set(currentVersion, forKey: versionKey)
    }
}
