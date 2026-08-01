import Foundation

/// Drives any provider that speaks the OpenAI `/chat/completions` shape with
/// function calling — which covers OpenAI, DeepSeek, Groq, LongCat, OpenRouter,
/// local servers, and more. Adding a provider = one more instance/preset.
struct OpenAICompatibleProvider: LLMProvider {
    let id: String
    let displayName: String
    let models: [String]
    let defaultModel: String
    let baseURL: URL
    var supportsImageInput: Bool = true

    func capabilities(for model: String) -> ModelCapabilities {
        let imageInput = supportsImageInput && Self.modelSupportsImageInput(model, providerID: id)
        if imageInput {
            return ModelCapabilities.visionText(
                supportsTools: true,
                supportsForcedToolChoice: id == "openai",
                supportsParallelToolCalls: id == "openai",
                supportsStreamingToolCalls: true,
                supportsReasoningSummary: id == "openai" && Self.modelSupportsReasoningSummary(model)
            )
        }
        return ModelCapabilities.textOnly(
            supportsTools: true,
            supportsForcedToolChoice: id == "openai",
            supportsParallelToolCalls: id == "openai",
            supportsStreamingToolCalls: true,
            supportsReasoningSummary: id == "openai" && Self.modelSupportsReasoningSummary(model)
        )
    }

    func complete(messages: [LLMMessage], tools: [ToolSpec], model: String) async throws -> LLMResponse {
        guard let auth = await ProviderCredentials.resolve(id) else {
            throw LLMError.noKey(displayName)
        }

        var payload: [String: Any] = [
            "model": model,
            "messages": messages.map(Self.encode),
        ]
        if !tools.isEmpty {
            payload["tools"] = tools.map { spec in
                ["type": "function",
                 "function": ["name": spec.name,
                              "description": spec.description,
                              "parameters": spec.parameters]]
            }
            payload["tool_choice"] = "auto"
        }
        var lastAuthError: LLMError?
        for endpoint in requestBaseURLs {
            let req = try Self.makeRequest(
                url: endpoint.appendingPathComponent("chat/completions"),
                bearerToken: auth.token,
                payload: payload
            )
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse else { throw LLMError.http(-1, "no response") }
            guard (200..<300).contains(http.statusCode) else {
                let error = LLMError.http(
                    http.statusCode,
                    String((String(data: data, encoding: .utf8) ?? "").prefix(400))
                )
                if id == "qwen-code" && (http.statusCode == 401 || http.statusCode == 403) {
                    lastAuthError = error
                    continue
                }
                throw error
            }
            return try Self.parse(data)
        }
        throw lastAuthError ?? LLMError.http(401, "Qwen Code key was rejected by all supported Alibaba regions.")
    }

    // MARK: - Streaming (SSE)

    func stream(messages: [LLMMessage], tools: [ToolSpec], model: String,
                onActivity: @escaping (LLMStreamActivity) -> Void,
                onText: @escaping (String) -> Void) async throws -> LLMResponse {
        guard let auth = await ProviderCredentials.resolve(id) else {
            throw LLMError.noKey(displayName)
        }

        var payload: [String: Any] = [
            "model": model,
            "messages": messages.map(Self.encode),
            "stream": true,
        ]
        // Only OpenAI/DeepSeek reliably support usage-in-stream; custom endpoints
        // may reject the option, so don't send it to them.
        if id == "openai" || id == "deepseek" {
            payload["stream_options"] = ["include_usage": true]
        }
        if !tools.isEmpty {
            payload["tools"] = tools.map { spec in
                ["type": "function",
                 "function": ["name": spec.name, "description": spec.description, "parameters": spec.parameters]]
            }
            payload["tool_choice"] = "auto"
        }
        var lastAuthError: LLMError?
        for endpoint in requestBaseURLs {
            let req = try Self.makeRequest(
                url: endpoint.appendingPathComponent("chat/completions"),
                bearerToken: auth.token,
                payload: payload
            )
            do {
                return try await Self.parseSSE(req, onActivity: onActivity, onText: onText)
            } catch let error as LLMError {
                if id == "qwen-code", case .http(let status, _) = error,
                   status == 401 || status == 403 {
                    lastAuthError = error
                    continue
                }
                throw error
            }
        }
        throw lastAuthError ?? LLMError.http(401, "Qwen Code key was rejected by all supported Alibaba regions.")
    }

    /// Builds a POST `URLRequest` for an OpenAI-shaped `/chat/completions` call.
    /// Shared by every OpenAI-compatible preset and by CopilotProvider (which
    /// passes Copilot's endpoint, bearer, and editor-identity headers) so the
    /// auth/content-type/body assembly can't drift between them.
    static func makeRequest(url: URL, bearerToken: String, payload: [String: Any],
                            extraHeaders: [String: String] = [:]) throws -> URLRequest {
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = LLMTransportPolicy.requestTimeoutSeconds
        req.setValue("Bearer \(bearerToken)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        for (field, value) in extraHeaders {
            req.setValue(value, forHTTPHeaderField: field)
        }
        req.httpBody = try JSONSerialization.data(withJSONObject: payload)
        return req
    }

    /// Parses an OpenAI-style `chat/completions` SSE stream. Shared by the
    /// OpenAI/DeepSeek/custom providers and (via its own request) Copilot.
    static func parseSSE(_ request: URLRequest,
                         onActivity: @escaping (LLMStreamActivity) -> Void,
                         onText: @escaping (String) -> Void) async throws -> LLMResponse {
        let (bytes, resp) = try await URLSession.shared.bytes(for: request)
        guard let http = resp as? HTTPURLResponse else { throw LLMError.http(-1, "no response") }
        guard (200..<300).contains(http.statusCode) else {
            var body = ""
            for try await line in bytes.lines { body += line; if body.count > 800 { break } }
            throw LLMError.http(http.statusCode, String(body.prefix(400)))
        }
        onActivity(.connected)

        var text = ""
        var toolAcc: [Int: (id: String, name: String, args: String)] = [:]
        var usage: TokenUsage?
        var isLimitReached = false

        for try await line in bytes.lines {
            // Cap accumulated streaming buffer size (10 MB)
            let currentBytes = text.utf8.count + toolAcc.values.reduce(0, { $0 + $1.args.utf8.count })
            if currentBytes > 10 * 1024 * 1024 {
                throw LLMError.decoding("Streaming buffer limit exceeded (10 MB)")
            }

            guard line.hasPrefix("data:") else { continue }
            let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
            if payload == "[DONE]" { break }
            guard let data = payload.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }

            if let u = obj["usage"] as? [String: Any],
               let p = u["prompt_tokens"] as? Int, let c = u["completion_tokens"] as? Int {
                usage = TokenUsage(promptTokens: p, completionTokens: c)
            }
            guard let choice = (obj["choices"] as? [[String: Any]])?.first else { continue }
            
            if let fr = choice["finish_reason"] as? String, fr == "length" {
                isLimitReached = true
            }
            
            guard let delta = choice["delta"] as? [String: Any] else { continue }

            if Self.containsReasoningProgress(delta) {
                onActivity(.reasoning)
            }

            if let chunk = delta["content"] as? String, !chunk.isEmpty {
                text += chunk
                onText(text)
            }
            if let calls = delta["tool_calls"] as? [[String: Any]] {
                if !calls.isEmpty { onActivity(.toolCall) }
                for call in calls {
                    let idx = call["index"] as? Int ?? 0
                    var acc = toolAcc[idx] ?? (id: "", name: "", args: "")
                    if let cid = call["id"] as? String, !cid.isEmpty { acc.id = cid }
                    if let fn = call["function"] as? [String: Any] {
                        if let n = fn["name"] as? String, !n.isEmpty { acc.name = n }
                        if let a = fn["arguments"] as? String { acc.args += a }
                    }
                    toolAcc[idx] = acc
                }
            }
        }

        var errorType: LLMResponseErrorType? = nil
        if isLimitReached {
            errorType = .outputLimitReached
        }

        let toolCalls = toolAcc.sorted { $0.key < $1.key }.map { _, v in
            LLMToolCall(id: v.id.isEmpty ? UUID().uuidString : v.id,
                        name: v.name,
                        argumentsJSON: v.args.isEmpty ? "{}" : v.args)
        }
        
        // Do not execute partial JSON tool arguments
        for call in toolCalls {
            if call.argumentsJSON.utf8.count > 1 * 1024 * 1024 { // 1 MB individual arg cap
                errorType = .toolCallIncomplete
            }
            let data = Data(call.argumentsJSON.utf8)
            if (try? JSONSerialization.jsonObject(with: data)) == nil {
                errorType = errorType ?? .malformedToolArguments
            }
        }

        return LLMResponse(content: text.isEmpty ? nil : text, toolCalls: toolCalls, usage: usage, errorType: errorType)
    }

    /// OpenAI-compatible gateways use several keys for hidden reasoning. Treat
    /// all known shapes as progress, but never append their contents to chat.
    static func containsReasoningProgress(_ delta: [String: Any]) -> Bool {
        for key in ["reasoning_content", "reasoning", "thinking"] {
            if let value = delta[key] as? String, !value.isEmpty { return true }
        }
        if let details = delta["reasoning_details"] as? [Any], !details.isEmpty { return true }
        return false
    }

    // MARK: - Encoding (shared with CopilotProvider, which is also OpenAI-shaped)

    static func encode(_ m: LLMMessage) -> [String: Any] {
        var dict: [String: Any] = ["role": m.role]
        if let images = m.images, !images.isEmpty {
            // Multimodal content: an array of text + image_url parts.
            var parts: [[String: Any]] = []
            if let t = m.content, !t.isEmpty { parts.append(["type": "text", "text": t]) }
            for img in images {
                parts.append(["type": "image_url",
                              "image_url": ["url": "data:\(img.mimeType);base64,\(img.base64)"]])
            }
            dict["content"] = parts
        } else {
            dict["content"] = m.content ?? NSNull()
        }
        if let name = m.name { dict["name"] = name }
        if let id = m.toolCallID { dict["tool_call_id"] = id }
        if let calls = m.toolCalls {
            dict["tool_calls"] = calls.map { c in
                ["id": c.id, "type": "function",
                 "function": ["name": c.name, "arguments": c.argumentsJSON]]
            }
        }
        return dict
    }

    // MARK: - Model listing

    /// Fetches the live model catalog from the OpenAI-compatible `/models` endpoint
    /// (OpenAI, DeepSeek, Grok, Mistral, Gemini, and most custom servers support it).
    /// Returns nil on any failure so the caller falls back to the static list.
    func fetchAvailableModels() async throws -> [String]? {
        guard let auth = await ProviderCredentials.resolve(id) else { return nil }
        for endpoint in requestBaseURLs {
            var req = URLRequest(url: endpoint.appendingPathComponent("models"))
            req.setValue("Bearer \(auth.token)", forHTTPHeaderField: "Authorization")

            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse else { continue }
            if id == "qwen-code" && (http.statusCode == 401 || http.statusCode == 403) {
                continue
            }
            guard (200..<300).contains(http.statusCode),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let rows = obj["data"] as? [[String: Any]] else { return nil }

            let ids = rows.compactMap { $0["id"] as? String }
                .map { $0.hasPrefix("models/") ? String($0.dropFirst("models/".count)) : $0 }
                .filter(Self.looksLikeChatModel)
            let unique = Array(Set(ids)).sorted(by: >)
            return unique.isEmpty ? nil : unique
        }
        return nil
    }

    /// Alibaba keys are region- and plan-bound. Try the Southeast Asia Token
    /// Plan endpoint first, then Coding Plan and standard ModelStudio routes.
    private var requestBaseURLs: [URL] {
        guard id == "qwen-code" else { return [baseURL] }
        return [
            URL(string: "https://token-plan.ap-southeast-1.maas.aliyuncs.com/compatible-mode/v1")!,
            baseURL,
            URL(string: "https://coding.dashscope.aliyuncs.com/v1")!,
            URL(string: "https://dashscope-intl.aliyuncs.com/compatible-mode/v1")!,
            URL(string: "https://dashscope.aliyuncs.com/compatible-mode/v1")!
        ]
    }

    /// Keeps text/vision chat models, drops the non-conversational entries every
    /// provider mixes into `/models` (embeddings, image/audio/video, moderation).
    static func looksLikeChatModel(_ id: String) -> Bool {
        let lower = id.lowercased()
        let drop = ["embedding", "embed", "imagen", "image", "tts", "audio",
                    "veo", "aqa", "rerank", "moderation", "whisper", "dall-e",
                    "transcribe", "speech"]
        return !drop.contains { lower.contains($0) }
    }

    static func modelSupportsImageInput(_ model: String, providerID: String) -> Bool {
        let lower = model.lowercased()
        if providerID == "openai" || providerID == "grok" {
            return true
        }
        if providerID == "openrouter" {
            // OpenRouter's free router filters its pool to models supporting
            // the request's required features, including image input.
            if lower == "openrouter/free" { return true }
            let visionMarkers = [
                "gpt-4o", "gpt-4.1", "gpt-5", "o3", "o4",
                "claude", "gemini", "grok-4", "vision", "llava", "pixtral"
            ]
            return visionMarkers.contains { lower.contains($0) }
        }
        if providerID == "custom" {
            let textOnlyMarkers = ["embedding", "embed", "rerank", "whisper", "tts", "audio"]
            return !textOnlyMarkers.contains { lower.contains($0) }
        }
        return true
    }

    static func modelSupportsReasoningSummary(_ model: String) -> Bool {
        let lower = model.lowercased()
        return lower.hasPrefix("gpt-5") || lower.hasPrefix("o")
    }

    // MARK: - Parsing

    static func parse(_ data: Data) throws -> LLMResponse {
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = obj["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any] else {
            throw LLMError.decoding("missing choices/message")
        }
        let content = message["content"] as? String
        var calls: [LLMToolCall] = []
        if let rawCalls = message["tool_calls"] as? [[String: Any]] {
            for rc in rawCalls {
                guard let fn = rc["function"] as? [String: Any],
                      let name = fn["name"] as? String else { continue }
                let id = (rc["id"] as? String) ?? UUID().uuidString
                let args = (fn["arguments"] as? String) ?? "{}"
                calls.append(LLMToolCall(id: id, name: name, argumentsJSON: args))
            }
        }

        var usage: TokenUsage?
        if let rawUsage = obj["usage"] as? [String: Any],
           let prompt = rawUsage["prompt_tokens"] as? Int,
           let completion = rawUsage["completion_tokens"] as? Int {
            usage = TokenUsage(promptTokens: prompt, completionTokens: completion)
        }

        var errorType: LLMResponseErrorType? = nil
        if (choices.first?["finish_reason"] as? String) == "length" {
            errorType = .outputLimitReached
        }

        return LLMResponse(content: content, toolCalls: calls, usage: usage, errorType: errorType)
    }
}

// MARK: - Built-in presets

extension OpenAICompatibleProvider {
    static let deepseek = OpenAICompatibleProvider(
        id: "deepseek",
        displayName: "DeepSeek",
        // `deepseek-chat`/`deepseek-reasoner` are deprecated (hard-removed
        // 2026-07-24) and were aliases for V4-Flash's non-thinking/thinking modes.
        models: ["deepseek-v4-flash", "deepseek-v4-pro"],
        defaultModel: "deepseek-v4-flash",
        baseURL: URL(string: "https://api.deepseek.com/v1")!,
        supportsImageInput: false)   // DeepSeek chat models are text-only

    static let openAI = OpenAICompatibleProvider(
        id: "openai",
        displayName: "OpenAI",
        // gpt-4o / o1-mini / o3-mini are superseded by the GPT-5 line.
        models: ["gpt-5.5", "gpt-5.4", "o4-mini", "gpt-4.1-nano"],
        defaultModel: "gpt-5.4",
        baseURL: URL(string: "https://api.openai.com/v1")!,
        supportsImageInput: true)

    static let grok = OpenAICompatibleProvider(
        id: "grok",
        displayName: "Grok (xAI)",
        models: ["grok-4.5", "grok-4.5-latest", "grok-4", "grok-3-mini"],
        defaultModel: "grok-4.5",
        baseURL: URL(string: "https://api.x.ai/v1")!,
        supportsImageInput: true)

    static let mistral = OpenAICompatibleProvider(
        id: "mistral",
        displayName: "Mistral",
        models: ["mistral-large-latest", "mistral-small-latest"],
        defaultModel: "mistral-large-latest",
        baseURL: URL(string: "https://api.mistral.ai/v1")!,
        supportsImageInput: false)

    static let opencode = OpenAICompatibleProvider(
        id: "opencode",
        displayName: "OpenCode Go",
        models: ["qwen2.5-coder-32b", "deepseek-coder-v2", "deepseek-v4-flash", "qwen3.6-plus"],
        defaultModel: "qwen2.5-coder-32b",
        baseURL: URL(string: "https://opencode.ai/zen/go/v1")!,
        supportsImageInput: false)

    static let openRouter = OpenAICompatibleProvider(
        id: "openrouter",
        displayName: "OpenRouter",
        models: [
            "openrouter/free",
            "openai/gpt-4o-mini",
            "openai/gpt-4o",
            "anthropic/claude-sonnet-4",
            "google/gemini-2.5-flash",
        ],
        defaultModel: "openai/gpt-4o-mini",
        baseURL: URL(string: "https://openrouter.ai/api/v1")!,
        supportsImageInput: true)

    /// Meituan LongCat API Platform. LongCat exposes an OpenAI-compatible
    /// Chat Completions and model-list surface under `/openai/v1`.
    static let longCat = OpenAICompatibleProvider(
        id: "longcat",
        displayName: "LongCat",
        models: ["LongCat-2.0"],
        defaultModel: "LongCat-2.0",
        baseURL: URL(string: "https://api.longcat.chat/openai/v1")!,
        supportsImageInput: false)

    static let groq = OpenAICompatibleProvider(
        id: "groq",
        displayName: "Groq",
        models: ["llama-3.3-70b-versatile", "llama-3.1-8b-instant", "mixtral-8x7b-32768"],
        defaultModel: "llama-3.3-70b-versatile",
        baseURL: URL(string: "https://api.groq.com/openai/v1")!,
        supportsImageInput: false)

    /// Alibaba Cloud Coding Plan (international). Coding Plan keys use this
    /// dedicated endpoint and are not interchangeable with standard DashScope keys.
    static let qwenCode = OpenAICompatibleProvider(
        id: "qwen-code",
        displayName: "Qwen Code",
        models: [
            "qwen3.8-max-preview",
            "qwen3-coder-plus",
            "qwen3-coder-next",
            "qwen3.7-plus",
            "qwen3.6-plus",
            "qwen3.5-plus"
        ],
        defaultModel: "qwen3-coder-plus",
        baseURL: URL(string: "https://coding-intl.dashscope.aliyuncs.com/v1")!,
        supportsImageInput: false)

    /// Kimi Code membership API. These keys are issued by the Kimi Code Console,
    /// not the separate pay-as-you-go Kimi Platform console.
    static let kimiCode = OpenAICompatibleProvider(
        id: "kimi-code",
        displayName: "Kimi Code",
        models: ["k3", "kimi-for-coding", "kimi-for-coding-highspeed"],
        defaultModel: "kimi-for-coding",
        baseURL: URL(string: "https://api.kimi.com/coding/v1")!,
        supportsImageInput: false)

    /// User-defined provider — base URL & model entered in Settings ("ext all").
    static func custom(baseURL: URL, model: String) -> OpenAICompatibleProvider {
        OpenAICompatibleProvider(
            id: "custom",
            displayName: "Custom",
            models: [model],
            defaultModel: model,
            baseURL: baseURL)
    }
}
