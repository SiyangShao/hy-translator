import Foundation
import HyTranslatorCore
import MLX
import MLXHuggingFace
import MLXLLM
import MLXLMCommon
import Tokenizers

private let benchLogging = ProcessInfo.processInfo.environment["HY_BENCH"] == "1"

public final class MLXTranslatorEngine: TranslationEngine, @unchecked Sendable {
    private let session: ChatSession
    private let defaults: ServerConfig
    private let promptBuilder = PromptBuilder()
    private let gate = AsyncGate()

    public init(config: ServerConfig) async throws {
        self.defaults = config

        // Keep the MLX buffer pool generous so it doesn't churn between requests.
        // Cap is an upper bound on cached free buffers, not a reservation.
        let cacheLimitMB = Int(ProcessInfo.processInfo.environment["HY_CACHE_MB"] ?? "") ?? 2048
        MLX.Memory.cacheLimit = cacheLimitMB * 1024 * 1024

        let url = URL(fileURLWithPath: config.modelPath)
        let container = try await loadModelContainer(from: url, using: #huggingFaceTokenizerLoader())
        self.session = ChatSession(
            container,
            generateParameters: .init(
                maxTokens: config.maxTokens,
                temperature: config.temperature,
                topP: config.topP,
                topK: config.topK,
                repetitionPenalty: config.repetitionPenalty
            )
        )

        _ = try? await session.respond(to: "Translate the following text into English.\n\n你好")
    }

    public func translate(_ request: TranslationRequest) async throws -> TranslationResponse {
        await gate.acquire()
        do {
            let response = try await Task(priority: .userInitiated) {
                try await translateLocked(request)
            }.value
            await gate.release()
            return response
        } catch {
            await gate.release()
            throw error
        }
    }

    private func translateLocked(_ request: TranslationRequest) async throws -> TranslationResponse {
        let start = DispatchTime.now()
        let prompt = try promptBuilder.build(request: request)
        await session.clear()
        session.generateParameters = .init(
            maxTokens: request.maxTokens ?? defaults.maxTokens,
            temperature: request.temperature ?? defaults.temperature,
            topP: request.topP ?? defaults.topP,
            topK: request.topK ?? defaults.topK,
            repetitionPenalty: request.repetitionPenalty ?? defaults.repetitionPenalty
        )

        var output = ""
        var info: GenerateCompletionInfo?
        for try await event in session.streamDetails(to: prompt, images: [], videos: []) {
            switch event {
            case .chunk(let text): output += text
            case .info(let value): info = value
            case .toolCall: break
            }
        }
        let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
        let elapsed = DispatchTime.now().uptimeNanoseconds - start.uptimeNanoseconds

        if benchLogging, let info {
            FileHandle.standardError.write(Data("bench: \(info.summary())\n".utf8))
        }

        let usage = info.map {
            Usage(
                promptTokens: $0.promptTokenCount,
                completionTokens: $0.generationTokenCount,
                totalTokens: $0.promptTokenCount + $0.generationTokenCount
            )
        } ?? Usage()

        return TranslationResponse(
            translation: trimmed,
            usage: usage,
            latencyMS: Int(elapsed / 1_000_000)
        )
    }
}

private actor AsyncGate {
    private var isLocked = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func acquire() async {
        if !isLocked {
            isLocked = true
            return
        }

        await withCheckedContinuation { continuation in
            waiters.append(continuation)
        }
    }

    func release() {
        if waiters.isEmpty {
            isLocked = false
        } else {
            waiters.removeFirst().resume()
        }
    }
}
