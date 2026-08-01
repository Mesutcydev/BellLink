import Foundation

/// Shown in PCC builds when the Private Cloud SDK path isn't compiled in.
struct UnavailablePrivateCloudComputeProvider: LLMProvider {
    let id = "apple-pcc"
    let displayName = "Apple Private Cloud — Beta"
    let models = ["Automatic", "Light", "Moderate", "Deep"]
    let defaultModel = "Automatic"
    let reasonMessage: String

    func capabilities(for model: String) -> ModelCapabilities {
        ModelCapabilities.textOnly(supportsTools: false)
    }

    func complete(messages: [LLMMessage], tools: [ToolSpec], model: String) async throws -> LLMResponse {
        throw AppleModelError.unavailable(reasonMessage)
    }

    func fetchAvailableModels() async throws -> [String]? { nil }
}

enum AppleModelError: LocalizedError {
    case unavailable(String)
    var errorDescription: String? {
        if case .unavailable(let message) = self { return message }
        return nil
    }
}
