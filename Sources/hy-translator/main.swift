import Foundation
import HyTranslatorCore
import HyTranslatorMLX

@main
struct HyTranslatorCommand {
    static func main() async throws {
        configureLoggingIfBundled()
        let config = try ConfigLoader.load()
        let engine = try await MLXTranslatorEngine(config: config)
        let router = Router(engine: engine)
        let server = try NativeHTTPServer(host: config.host, port: config.port, router: router)
        server.start()
        print("hy-translator listening on http://\(config.host):\(config.port)")
        print("model path: \(config.modelPath)")
        await server.waitForever()
    }

    private static func configureLoggingIfBundled() {
        let bundlePath = Bundle.main.bundlePath
        guard bundlePath.hasSuffix(".app") else { return }
        let fm = FileManager.default
        guard let logsDir = fm.urls(for: .libraryDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Logs", isDirectory: true) else { return }
        try? fm.createDirectory(at: logsDir, withIntermediateDirectories: true)
        let logFile = logsDir.appendingPathComponent("hy-translator.log").path
        _ = freopen(logFile, "a", stdout)
        _ = freopen(logFile, "a", stderr)
        setlinebuf(stdout)
        setlinebuf(stderr)
    }
}
