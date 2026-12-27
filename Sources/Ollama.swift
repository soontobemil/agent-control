import Foundation

// Only contact the local daemon, even when the system uses a proxy or the
// endpoint returns a redirect. Do not call pull, launch a server or load on open.
private final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession, task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

enum Ollama {
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.connectionProxyDictionary = [:]
        config.urlCredentialStorage = nil
        config.httpCookieStorage = nil
        config.urlCache = nil
        config.timeoutIntervalForResource = 100
        return URLSession(configuration: config, delegate: NoRedirect(), delegateQueue: nil)
    }()
    private struct Model: Decodable {
        let name: String
        let size: Int64
        let remote_host: String?
        let remote_model: String?
        var local: Bool {
            remote_host == nil && remote_model == nil && size > 1_048_576 && !name.isEmpty
                && !name.lowercased().contains("cloud") && !name.contains("://") && !name.contains("@")
        }
    }
    private struct ListResponse: Decodable { let models: [Model] }
    private struct Details: Decodable {
        let remote_host: String?
        let remote_model: String?
        let capabilities: [String]?
        let model_info: Info?
        struct Info: Decodable {
            let parameters: Int64?
            enum CodingKeys: String, CodingKey { case parameters = "general.parameter_count" }
        }
    }
    private struct Reply: Decodable {
        struct Message: Decodable { let content: String }
        let message: Message
    }

    private static func request<T: Decodable>(_ path: String, body: [String: Any]? = nil) async throws -> T {
        var req = URLRequest(url: URL(string: "http://127.0.0.1:11434/api/" + path)!)
        req.timeoutInterval = path == "chat" ? 90 : 5
        if let body {
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, response) = try await session.data(for: req)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
            let reply = try? JSONDecoder().decode(T.self, from: data)
        else {
            throw LocalError(
                bilingual(
                    "Ollama couldn’t complete the request. Check the local model and try again.",
                    "Ollama 요청을 완료할 수 없습니다. 로컬 모델을 확인하고 다시 시도하세요."))
        }
        return reply
    }

    static func models() async throws -> [String] {
        let result: ListResponse = try await request("tags")
        return result.models.filter(\.local).map(\.name).sorted()
    }

    static func answer(_ prompt: AskPrompt, model: String) async throws -> String {
        let unavailable = LocalError(
            bilingual(
                "Choose an installed, local text model. Cloud and unverified models are blocked.",
                "설치된 로컬 텍스트 모델을 선택하세요. 클라우드 모델과 확인되지 않은 모델은 차단됩니다."))
        guard try await models().contains(model) else { throw unavailable }
        // Recheck just before sending any context. Remote aliases can have an ordinary local tag.
        let details: Details = try await request("show", body: ["model": model])
        guard details.remote_host == nil, details.remote_model == nil,
            (details.model_info?.parameters ?? 0) > 0,
            details.capabilities?.contains("completion") != false
        else { throw unavailable }
        try Task.checkCancellation()
        var body: [String: Any] = [
            "model": model, "stream": false, "keep_alive": 0,
            "messages": [
                ["role": "system", "content": prompt.instructions],
                ["role": "user", "content": prompt.input],
            ],
            "options": ["num_predict": 320, "temperature": 0.2],
        ]
        if details.capabilities?.contains("thinking") == true { body["think"] = false }
        let reply: Reply = try await request("chat", body: body)
        return reply.message.content
    }
}
