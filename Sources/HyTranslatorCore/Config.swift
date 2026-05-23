import Foundation

public struct ServerConfig: Sendable {
    public var host: String
    public var port: UInt16
    public var modelPath: String
    public var maxTokens: Int
    public var temperature: Float
    public var topP: Float
    public var topK: Int
    public var repetitionPenalty: Float

    public init(
        host: String = "127.0.0.1",
        port: UInt16 = 53127,
        modelPath: String = ".models/hy-mt2-1.8b-4bit",
        maxTokens: Int = 4096,
        temperature: Float = 0.7,
        topP: Float = 0.6,
        topK: Int = 20,
        repetitionPenalty: Float = 1.05
    ) {
        self.host = host
        self.port = port
        self.modelPath = modelPath
        self.maxTokens = maxTokens
        self.temperature = temperature
        self.topP = topP
        self.topK = topK
        self.repetitionPenalty = repetitionPenalty
    }
}

public enum ConfigLoader {
    public static func load(environment: [String: String] = ProcessInfo.processInfo.environment) throws -> ServerConfig {
        var config = ServerConfig()

        if let host = environment["HY_HOST"], !host.isEmpty {
            config.host = host
        }
        if let port = environment["HY_PORT"].flatMap(UInt16.init) {
            config.port = port
        }
        if let modelPath = environment["HY_MODEL_PATH"], !modelPath.isEmpty {
            config.modelPath = modelPath
        } else {
            config.modelPath = resolveModelPath(default: config.modelPath)
        }
        if let maxTokens = environment["HY_MAX_TOKENS"].flatMap(Int.init) {
            config.maxTokens = maxTokens
        }
        if let temperature = environment["HY_TEMPERATURE"].flatMap(Float.init) {
            config.temperature = temperature
        }
        if let topP = environment["HY_TOP_P"].flatMap(Float.init) {
            config.topP = topP
        }
        if let topK = environment["HY_TOP_K"].flatMap(Int.init) {
            config.topK = topK
        }
        if let repetitionPenalty = environment["HY_REPETITION_PENALTY"].flatMap(Float.init) {
            config.repetitionPenalty = repetitionPenalty
        }

        return config
    }

    private static func resolveModelPath(default defaultPath: String) -> String {
        let fm = FileManager.default
        if fm.fileExists(atPath: defaultPath) {
            return defaultPath
        }
        if let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            let modelName = (defaultPath as NSString).lastPathComponent
            let candidate = appSupport
                .appendingPathComponent("hy-translator/models", isDirectory: true)
                .appendingPathComponent(modelName, isDirectory: true)
                .path
            if fm.fileExists(atPath: candidate) {
                return candidate
            }
        }
        return defaultPath
    }
}
