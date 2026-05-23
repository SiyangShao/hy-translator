import Foundation
import HyTranslatorCore
import HyTranslatorMLX
import MLX

@MainActor
final class ServerController: ObservableObject {
    enum Status: Equatable {
        case idle
        case loadingModel
        case running
        case stopped
        case failed(String)
    }

    @Published private(set) var status: Status = .idle
    @Published private(set) var activeSettings: AppSettings

    private var engine: MLXTranslatorEngine?
    private var server: NativeHTTPServer?
    private var currentTask: Task<Void, Never>?
    private var loadedModelPath: String?
    private var loadedCacheMB: Int?

    init(initialSettings: AppSettings) {
        self.activeSettings = initialSettings
    }

    func applyAndStart(_ settings: AppSettings) {
        currentTask?.cancel()
        currentTask = Task { await applyAsync(settings) }
    }

    func stop() {
        currentTask?.cancel()
        server?.cancel()
        server = nil
        status = .stopped
    }

    private func applyAsync(_ settings: AppSettings) async {
        activeSettings = settings
        AppSettingsStore.save(settings)

        let needsModelReload =
            engine == nil
            || loadedModelPath != settings.modelPath
            || loadedCacheMB != settings.cacheMB

        if needsModelReload {
            status = .loadingModel
            MLX.Memory.cacheLimit = settings.cacheMB * 1024 * 1024
            do {
                engine = try await MLXTranslatorEngine(config: settings.serverConfig)
                loadedModelPath = settings.modelPath
                loadedCacheMB = settings.cacheMB
            } catch {
                status = .failed("model load failed: \(error.localizedDescription)")
                engine = nil
                loadedModelPath = nil
                return
            }
        }

        server?.cancel()
        server = nil

        guard let engine else {
            status = .failed("engine missing after load")
            return
        }

        do {
            let router = Router(engine: engine)
            let newServer = try NativeHTTPServer(
                host: settings.host, port: settings.port, router: router
            )
            newServer.start()
            server = newServer
            status = .running
        } catch {
            status = .failed("bind failed on \(settings.host):\(settings.port): \(error.localizedDescription)")
        }
    }
}
