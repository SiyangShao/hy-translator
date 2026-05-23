import Foundation

public struct Router: Sendable {
    private let engine: any TranslationEngine
    private let modelID: String

    public init(engine: any TranslationEngine, modelID: String = "tencent/Hy-MT2-1.8B") {
        self.engine = engine
        self.modelID = modelID
    }

    public func route(_ request: HTTPRequest) async -> HTTPResponse {
        do {
            switch (request.method.uppercased(), request.path) {
            case ("GET", "/health"):
                return try .json(["status": "ok"])
            case ("POST", "/translate"):
                return try await translate(request)
            case ("GET", "/v1/models"):
                return try models()
            case ("POST", "/v1/chat/completions"):
                return try await chatCompletion(request)
            case ("POST", _), ("GET", _):
                throw APIError.notFound
            default:
                throw APIError.methodNotAllowed
            }
        } catch let error as APIError {
            return errorResponse(error)
        } catch {
            return errorResponse(.internalError(String(describing: error)))
        }
    }

    private func translate(_ request: HTTPRequest) async throws -> HTTPResponse {
        let decoded = try decode(TranslationRequest.self, from: request.body)
        let response = try await engine.translate(decoded)
        return try .json(response)
    }

    private func models() throws -> HTTPResponse {
        try .json(
            ModelListResponse(
                object: "list",
                data: [
                    .init(id: modelID, object: "model", ownedBy: "local")
                ]
            )
        )
    }

    private func chatCompletion(_ request: HTTPRequest) async throws -> HTTPResponse {
        let decoded = try decode(ChatCompletionRequest.self, from: request.body)
        if decoded.stream == true {
            throw APIError.badRequest("streaming is not supported")
        }

        guard let lastUserMessage = decoded.messages.last(where: { $0.role == "user" }) else {
            throw APIError.badRequest("messages must include a user message")
        }

        let targetLanguage = decoded.targetLang ?? inferTargetLanguage(from: decoded.messages) ?? "English"
        let sourceLanguage = decoded.sourceLang
        let response = try await engine.translate(
            TranslationRequest(
                text: lastUserMessage.content,
                sourceLang: sourceLanguage,
                targetLang: targetLanguage,
                maxTokens: decoded.maxTokens,
                temperature: decoded.temperature,
                topP: decoded.topP
            )
        )

        return try .json(
            ChatCompletionResponse(
                id: "chatcmpl-\(UUID().uuidString)",
                object: "chat.completion",
                created: Int(Date().timeIntervalSince1970),
                model: decoded.model ?? modelID,
                choices: [
                    .init(
                        index: 0,
                        message: .init(role: "assistant", content: response.translation),
                        finishReason: "stop"
                    )
                ],
                usage: response.usage
            )
        )
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try JSONDecoder.api.decode(type, from: data)
        } catch {
            throw APIError.badRequest("invalid JSON body")
        }
    }

    private func inferTargetLanguage(from messages: [ChatCompletionRequest.Message]) -> String? {
        let joined = messages.map(\.content).joined(separator: "\n").lowercased()
        let patterns = [
            ("chinese", "Chinese"),
            ("中文", "Chinese"),
            ("english", "English"),
            ("英文", "English"),
            ("japanese", "Japanese"),
            ("日文", "Japanese"),
            ("korean", "Korean"),
            ("韩文", "Korean"),
        ]

        for (needle, language) in patterns where joined.contains(needle) {
            return language
        }
        return nil
    }

    private func errorResponse(_ error: APIError) -> HTTPResponse {
        let payload = ["error": error.message]
        let body = (try? JSONEncoder.api.encode(payload)) ?? Data()
        return HTTPResponse(
            status: error.status,
            headers: ["Content-Type": "application/json; charset=utf-8"],
            body: body
        )
    }
}
