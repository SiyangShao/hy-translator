import Foundation
import HyTranslatorCore

@main
struct HyTranslatorUnitTests {
    static func main() async throws {
        try promptBuilderBuildsTranslationOnlyPrompt()
        try promptBuilderIncludesAdditionalInstruction()
        languageMapperHandlesCommonAliases()
        languageMapperTitleCasesUnknownNames()
        try await translateRoute()
        try await translateRejectsInvalidJSON()
        try await modelsRoute()
        try await chatCompletionRouteMapsLastUserMessage()
        try await chatCompletionRejectsStreaming()
        print("hy-translator unit tests passed")
    }

    private static func promptBuilderBuildsTranslationOnlyPrompt() throws {
        let prompt = try PromptBuilder().build(
            request: TranslationRequest(
                text: "今天天气真好。",
                sourceLang: "zh",
                targetLang: "en"
            )
        )

        expect(prompt.contains("from Chinese into English"))
        expect(prompt.contains("Only output the translation"))
        expect(prompt.hasSuffix("今天天气真好。"))
    }

    private static func promptBuilderIncludesAdditionalInstruction() throws {
        let prompt = try PromptBuilder().build(
            request: TranslationRequest(
                text: "Hello",
                targetLang: "Chinese",
                instruction: "Use formal tone."
            )
        )

        expect(prompt.contains("Additional instruction: Use formal tone."))
    }

    private static func languageMapperHandlesCommonAliases() {
        expect(LanguageMapper.normalize("zh") == "Chinese")
        expect(LanguageMapper.normalize("中文") == "Chinese")
        expect(LanguageMapper.normalize("EN") == "English")
        expect(LanguageMapper.normalize("ja") == "Japanese")
    }

    private static func languageMapperTitleCasesUnknownNames() {
        expect(LanguageMapper.normalize("brazilian portuguese") == "Brazilian Portuguese")
    }

    private static func translateRoute() async throws {
        let router = Router(engine: FakeEngine())
        let body = try JSONEncoder.api.encode(
            TranslationRequest(text: "Hello", sourceLang: "en", targetLang: "zh")
        )

        let response = await router.route(HTTPRequest(method: "POST", path: "/translate", body: body))
        expect(response.status == 200)

        let decoded = try JSONDecoder.api.decode(TranslationResponse.self, from: response.body)
        expect(decoded.translation == "translated: Hello")
    }

    private static func translateRejectsInvalidJSON() async throws {
        let router = Router(engine: FakeEngine())
        let response = await router.route(
            HTTPRequest(method: "POST", path: "/translate", body: Data("{".utf8))
        )

        expect(response.status == 400)
    }

    private static func modelsRoute() async throws {
        let router = Router(engine: FakeEngine())
        let response = await router.route(HTTPRequest(method: "GET", path: "/v1/models"))

        expect(response.status == 200)
        let decoded = try JSONDecoder.api.decode(ModelListResponse.self, from: response.body)
        expect(decoded.data.first?.id == "tencent/Hy-MT2-1.8B")
    }

    private static func chatCompletionRouteMapsLastUserMessage() async throws {
        let router = Router(engine: FakeEngine())
        let body = try JSONEncoder.api.encode(
            ChatCompletionRequest(
                model: "hy-local",
                messages: [
                    .init(role: "system", content: "Translate to Chinese."),
                    .init(role: "user", content: "Hello"),
                ],
                stream: false,
                targetLang: nil,
                sourceLang: "English",
                maxTokens: 64,
                temperature: 0,
                topP: 1
            )
        )

        let response = await router.route(
            HTTPRequest(method: "POST", path: "/v1/chat/completions", body: body)
        )

        expect(response.status == 200)
        let decoded = try JSONDecoder.api.decode(ChatCompletionResponse.self, from: response.body)
        expect(decoded.choices.first?.message.content == "translated: Hello")
        expect(decoded.model == "hy-local")
    }

    private static func chatCompletionRejectsStreaming() async throws {
        let router = Router(engine: FakeEngine())
        let body = try JSONEncoder.api.encode(
            ChatCompletionRequest(
                model: nil,
                messages: [.init(role: "user", content: "Hello")],
                stream: true,
                targetLang: "Chinese",
                sourceLang: nil,
                maxTokens: nil,
                temperature: nil,
                topP: nil
            )
        )

        let response = await router.route(
            HTTPRequest(method: "POST", path: "/v1/chat/completions", body: body)
        )

        expect(response.status == 400)
    }

    private static func expect(_ condition: @autoclosure () -> Bool, _ message: String = "assertion failed") {
        guard condition() else {
            fatalError(message)
        }
    }
}

private actor FakeEngine: TranslationEngine {
    func translate(_ request: TranslationRequest) async throws -> TranslationResponse {
        TranslationResponse(
            translation: "translated: \(request.text)",
            usage: Usage(promptTokens: 1, completionTokens: 2, totalTokens: 3),
            latencyMS: 1
        )
    }
}
