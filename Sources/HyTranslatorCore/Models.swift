import Foundation

public struct TranslationRequest: Codable, Equatable, Sendable {
    public var text: String
    public var sourceLang: String?
    public var targetLang: String
    public var instruction: String?
    public var maxTokens: Int?
    public var temperature: Float?
    public var topP: Float?
    public var topK: Int?
    public var repetitionPenalty: Float?

    enum CodingKeys: String, CodingKey {
        case text
        case sourceLang = "source_lang"
        case targetLang = "target_lang"
        case instruction
        case maxTokens = "max_tokens"
        case temperature
        case topP = "top_p"
        case topK = "top_k"
        case repetitionPenalty = "repetition_penalty"
    }

    public init(
        text: String,
        sourceLang: String? = nil,
        targetLang: String,
        instruction: String? = nil,
        maxTokens: Int? = nil,
        temperature: Float? = nil,
        topP: Float? = nil,
        topK: Int? = nil,
        repetitionPenalty: Float? = nil
    ) {
        self.text = text
        self.sourceLang = sourceLang
        self.targetLang = targetLang
        self.instruction = instruction
        self.maxTokens = maxTokens
        self.temperature = temperature
        self.topP = topP
        self.topK = topK
        self.repetitionPenalty = repetitionPenalty
    }
}

public struct Usage: Codable, Equatable, Sendable {
    public var promptTokens: Int?
    public var completionTokens: Int?
    public var totalTokens: Int?

    enum CodingKeys: String, CodingKey {
        case promptTokens = "prompt_tokens"
        case completionTokens = "completion_tokens"
        case totalTokens = "total_tokens"
    }

    public init(promptTokens: Int? = nil, completionTokens: Int? = nil, totalTokens: Int? = nil) {
        self.promptTokens = promptTokens
        self.completionTokens = completionTokens
        self.totalTokens = totalTokens
    }
}

public struct TranslationResponse: Codable, Equatable, Sendable {
    public var translation: String
    public var usage: Usage
    public var latencyMS: Int

    enum CodingKeys: String, CodingKey {
        case translation
        case usage
        case latencyMS = "latency_ms"
    }

    public init(translation: String, usage: Usage, latencyMS: Int) {
        self.translation = translation
        self.usage = usage
        self.latencyMS = latencyMS
    }
}

public struct ModelListResponse: Codable, Equatable, Sendable {
    public struct Model: Codable, Equatable, Sendable {
        public var id: String
        public var object: String
        public var ownedBy: String

        enum CodingKeys: String, CodingKey {
            case id
            case object
            case ownedBy = "owned_by"
        }
    }

    public var object: String
    public var data: [Model]
}

public struct ChatCompletionRequest: Codable, Equatable, Sendable {
    public struct Message: Codable, Equatable, Sendable {
        public var role: String
        public var content: String

        public init(role: String, content: String) {
            self.role = role
            self.content = content
        }
    }

    public var model: String?
    public var messages: [Message]
    public var stream: Bool?
    public var targetLang: String?
    public var sourceLang: String?
    public var maxTokens: Int?
    public var temperature: Float?
    public var topP: Float?

    enum CodingKeys: String, CodingKey {
        case model
        case messages
        case stream
        case targetLang = "target_lang"
        case sourceLang = "source_lang"
        case maxTokens = "max_tokens"
        case temperature
        case topP = "top_p"
    }

    public init(
        model: String? = nil,
        messages: [Message],
        stream: Bool? = nil,
        targetLang: String? = nil,
        sourceLang: String? = nil,
        maxTokens: Int? = nil,
        temperature: Float? = nil,
        topP: Float? = nil
    ) {
        self.model = model
        self.messages = messages
        self.stream = stream
        self.targetLang = targetLang
        self.sourceLang = sourceLang
        self.maxTokens = maxTokens
        self.temperature = temperature
        self.topP = topP
    }
}

public struct ChatCompletionResponse: Codable, Equatable, Sendable {
    public struct Choice: Codable, Equatable, Sendable {
        public struct Message: Codable, Equatable, Sendable {
            public var role: String
            public var content: String
        }

        public var index: Int
        public var message: Message
        public var finishReason: String

        enum CodingKeys: String, CodingKey {
            case index
            case message
            case finishReason = "finish_reason"
        }
    }

    public var id: String
    public var object: String
    public var created: Int
    public var model: String
    public var choices: [Choice]
    public var usage: Usage
}
