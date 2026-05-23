import Foundation

public protocol TranslationEngine: Sendable {
    func translate(_ request: TranslationRequest) async throws -> TranslationResponse
}

public actor SerialTranslatorEngine: TranslationEngine {
    public typealias Generate = @Sendable (TranslationRequest) async throws -> TranslationResponse

    private let generate: Generate

    public init(generate: @escaping Generate) {
        self.generate = generate
    }

    public func translate(_ request: TranslationRequest) async throws -> TranslationResponse {
        try validate(request)
        return try await generate(request)
    }

    private func validate(_ request: TranslationRequest) throws {
        guard !request.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw APIError.badRequest("text is required")
        }
        guard LanguageMapper.normalize(request.targetLang) != nil else {
            throw APIError.badRequest("target_lang is required")
        }
        if let maxTokens = request.maxTokens, maxTokens <= 0 {
            throw APIError.badRequest("max_tokens must be greater than zero")
        }
        if let temperature = request.temperature, temperature < 0 {
            throw APIError.badRequest("temperature must be non-negative")
        }
        if let topP = request.topP, topP < 0 || topP > 1 {
            throw APIError.badRequest("top_p must be between 0 and 1")
        }
    }
}
