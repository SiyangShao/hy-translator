import Foundation
import HyTranslatorCore

struct AppSettings: Equatable, Sendable {
    var host: String
    var port: UInt16
    var modelPath: String
    var cacheMB: Int

    static let defaults = AppSettings(
        host: "127.0.0.1",
        port: 53127,
        modelPath: defaultModelPath(),
        cacheMB: 2048
    )

    var serverConfig: ServerConfig {
        ServerConfig(host: host, port: port, modelPath: modelPath)
    }

    private static func defaultModelPath() -> String {
        let fm = FileManager.default
        if let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            let candidate = appSupport
                .appendingPathComponent("hy-translator/models/hy-mt2-1.8b-4bit", isDirectory: true)
                .path
            if fm.fileExists(atPath: candidate) {
                return candidate
            }
        }
        return ".models/hy-mt2-1.8b-4bit"
    }
}

enum AppSettingsStore {
    private static let key = "hy-translator.settings"

    static func load() -> AppSettings {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode(StoredSettings.self, from: data)
        else {
            return .defaults
        }
        return AppSettings(
            host: decoded.host,
            port: decoded.port,
            modelPath: decoded.modelPath,
            cacheMB: decoded.cacheMB
        )
    }

    static func save(_ settings: AppSettings) {
        let stored = StoredSettings(
            host: settings.host,
            port: settings.port,
            modelPath: settings.modelPath,
            cacheMB: settings.cacheMB
        )
        if let data = try? JSONEncoder().encode(stored) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    private struct StoredSettings: Codable {
        var host: String
        var port: UInt16
        var modelPath: String
        var cacheMB: Int
    }
}
