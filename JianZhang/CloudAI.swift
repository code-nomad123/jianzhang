import Foundation

/// 可选的大模型服务商（全部走 OpenAI 兼容的 chat/completions 接口）
enum LLMProvider: String, CaseIterable, Identifiable {
    case zhipu
    case siliconflow
    case dashscope
    case deepseek
    case custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .zhipu: return "智谱（GLM-4-Flash 免费）"
        case .siliconflow: return "硅基流动（有免费模型）"
        case .dashscope: return "通义千问（有免费额度）"
        case .deepseek: return "DeepSeek（按量付费）"
        case .custom: return "自定义（OpenAI 兼容）"
        }
    }

    var baseURL: String {
        switch self {
        case .zhipu: return "https://open.bigmodel.cn/api/paas/v4"
        case .siliconflow: return "https://api.siliconflow.cn/v1"
        case .dashscope: return "https://dashscope.aliyuncs.com/compatible-mode/v1"
        case .deepseek: return "https://api.deepseek.com"
        case .custom: return ""
        }
    }

    var model: String {
        switch self {
        case .zhipu: return "glm-4-flash"
        case .siliconflow: return "Qwen/Qwen2.5-7B-Instruct"
        case .dashscope: return "qwen-turbo"
        case .deepseek: return "deepseek-chat"
        case .custom: return ""
        }
    }

    var hint: String {
        switch self {
        case .zhipu:
            return "去 open.bigmodel.cn 用手机号注册 → 控制台创建 API Key 复制进来。GLM 的 Flash 系列是免费模型（以官网当前价格为准）。"
        case .siliconflow:
            return "去 cloud.siliconflow.cn 注册 → 新建 API 密钥。模型广场里标着「免费」的模型可直接用，把模型名填到下栏。"
        case .dashscope:
            return "去阿里云百炼 dashscope.console.aliyun.com 开通 → 创建 API-KEY。新账号有免费额度，用完后按量计费。"
        case .deepseek:
            return "去 platform.deepseek.com 注册 → 创建 API Key。按 token 计费，很便宜，但需要充值。"
        case .custom:
            return "填任意 OpenAI 兼容接口的 https 地址（如 https://…/v1），有 Key 就填、没有可留空。"
        }
    }
}

/// 云端大模型配置，保存在本机 UserDefaults 里
enum LLMStore {
    private static let defaults = UserDefaults.standard

    static var provider: LLMProvider {
        get { LLMProvider(rawValue: defaults.string(forKey: "llm.provider") ?? "") ?? .zhipu }
        set { defaults.set(newValue.rawValue, forKey: "llm.provider") }
    }

    static var baseURL: String {
        get { defaults.string(forKey: "llm.baseURL") ?? "" }
        set { defaults.set(newValue, forKey: "llm.baseURL") }
    }

    static var model: String {
        get { defaults.string(forKey: "llm.model") ?? "" }
        set { defaults.set(newValue, forKey: "llm.model") }
    }

    static var apiKey: String {
        get { defaults.string(forKey: "llm.apiKey") ?? "" }
        set { defaults.set(newValue, forKey: "llm.apiKey") }
    }

    /// 实际生效的配置：留空的 URL / 模型名回退到当前服务商的默认值
    static var current: (provider: LLMProvider, baseURL: String, model: String, apiKey: String) {
        let p = provider
        let base = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let modelName = model.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        return (p, base.isEmpty ? p.baseURL : base, modelName.isEmpty ? p.model : modelName, key)
    }

    static var isConfigured: Bool {
        let c = current
        guard !c.baseURL.isEmpty, !c.model.isEmpty else { return false }
        return c.provider == .custom || !c.apiKey.isEmpty
    }

    static var displayName: String {
        let c = current
        return "\(c.provider.title) · \(c.model)"
    }
}

/// OpenAI 兼容的 chat/completions 调用
enum CloudAI {
    struct Reply {
        let content: String
        let thinking: String?
    }

    struct CloudError: LocalizedError {
        let message: String
        init(_ message: String) { self.message = message }
        var errorDescription: String? { message }
    }

    static func chat(instructions: String, prompt: String) async throws -> Reply {
        let config = LLMStore.current
        guard let url = endpointURL(base: config.baseURL) else {
            throw CloudError("接口地址无效")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 45
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !config.apiKey.isEmpty {
            request.setValue("Bearer \(config.apiKey)", forHTTPHeaderField: "Authorization")
        }
        let body: [String: Any] = [
            "model": config.model,
            "messages": [
                ["role": "system", "content": instructions],
                ["role": "user", "content": prompt]
            ],
            "temperature": 0.6,
            "stream": false
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            throw CloudError(parseError(data) ?? "HTTP \(status)")
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let content = message["content"] as? String else {
            throw CloudError("返回格式无法解析")
        }
        let reasoning = (message["reasoning_content"] as? String) ?? (message["reasoning"] as? String)
        return Reply(content: content, thinking: reasoning)
    }

    private static func endpointURL(base: String) -> URL? {
        let trimmed = base.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.hasSuffix("/chat/completions") {
            return URL(string: trimmed)
        }
        let noSlash = trimmed.hasSuffix("/") ? String(trimmed.dropLast()) : trimmed
        return URL(string: noSlash + "/chat/completions")
    }

    private static func parseError(_ data: Data) -> String? {
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let err = json["error"] as? [String: Any], let msg = err["message"] as? String {
                return msg
            }
            if let msg = json["message"] as? String { return msg }
            if let msg = json["msg"] as? String { return msg }
        }
        let text = String(data: data, encoding: .utf8) ?? ""
        return text.isEmpty ? nil : String(text.prefix(120))
    }
}
