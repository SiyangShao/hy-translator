import SwiftUI
import AppKit

struct ContentView: View {
    @EnvironmentObject private var controller: ServerController
    @State private var draft: AppSettings = AppSettingsStore.load()

    var body: some View {
        HSplitView {
            settingsPane
                .frame(minWidth: 280, idealWidth: 320)
                .padding()

            apiPane
                .frame(minWidth: 420)
                .padding()
        }
        .frame(minWidth: 760, minHeight: 460)
    }

    private var settingsPane: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                statusDot
                Text(statusLabel)
                    .font(.headline)
                Spacer()
            }
            if case .failed(let msg) = controller.status {
                Text(msg)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .textSelection(.enabled)
            }

            Divider()

            Text("Settings").font(.headline)

            Form {
                TextField("Host", text: $draft.host)
                portField
                modelPicker
                cacheField
            }

            HStack {
                Button("Apply & Restart") {
                    controller.applyAndStart(draft)
                }
                .buttonStyle(.borderedProminent)
                .disabled(draft == controller.activeSettings && controller.status == .running)

                Button("Stop") {
                    controller.stop()
                }
                .disabled(controller.status != .running)
            }

            Spacer()
        }
    }

    private var apiPane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Endpoints")
                    .font(.title2)
                    .bold()

                Text(baseURL)
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)

                ForEach(endpointGroups, id: \.title) { group in
                    endpointBlock(group)
                }
            }
        }
    }

    @ViewBuilder private var portField: some View {
        HStack {
            Text("Port")
                .frame(width: 70, alignment: .leading)
            TextField("Port", value: $draft.port, format: .number.grouping(.never))
                .textFieldStyle(.roundedBorder)
        }
    }

    @ViewBuilder private var modelPicker: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Model")
                    .frame(width: 70, alignment: .leading)
                Picker("", selection: $draft.modelPath) {
                    ForEach(discoveredModels(), id: \.self) { path in
                        Text((path as NSString).lastPathComponent).tag(path)
                    }
                    if !discoveredModels().contains(draft.modelPath) {
                        Text("custom").tag(draft.modelPath)
                    }
                }
                .labelsHidden()
            }
            Text(draft.modelPath)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
        }
    }

    @ViewBuilder private var cacheField: some View {
        HStack {
            Text("Cache MB")
                .frame(width: 70, alignment: .leading)
            TextField("Cache MB", value: $draft.cacheMB, format: .number.grouping(.never))
                .textFieldStyle(.roundedBorder)
        }
    }

    private var statusDot: some View {
        Circle()
            .fill(statusColor)
            .frame(width: 10, height: 10)
    }

    private var statusColor: Color {
        switch controller.status {
        case .running: .green
        case .loadingModel: .orange
        case .stopped, .idle: .gray
        case .failed: .red
        }
    }

    private var statusLabel: String {
        switch controller.status {
        case .idle: "Idle"
        case .loadingModel: "Loading model…"
        case .running: "Running \(controller.activeSettings.host):\(controller.activeSettings.port)"
        case .stopped: "Stopped"
        case .failed: "Error"
        }
    }

    private var baseURL: String {
        "http://\(controller.activeSettings.host):\(controller.activeSettings.port)"
    }

    private func endpointBlock(_ group: EndpointGroup) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(group.title).bold()
            Text(group.summary)
                .font(.caption)
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 0) {
                ZStack(alignment: .topTrailing) {
                    Text(group.example(baseURL))
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.gray.opacity(0.1), in: RoundedRectangle(cornerRadius: 6))
                    Button("Copy") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(group.example(baseURL), forType: .string)
                    }
                    .controlSize(.small)
                    .padding(6)
                }
            }
        }
    }

    private struct EndpointGroup {
        let title: String
        let summary: String
        let example: (String) -> String
    }

    private var endpointGroups: [EndpointGroup] {
        [
            EndpointGroup(
                title: "GET /health",
                summary: "Liveness probe.",
                example: { "curl \($0)/health" }
            ),
            EndpointGroup(
                title: "POST /translate",
                summary: "Single-shot translation. source_lang optional.",
                example: { url in
                    """
                    curl -X POST \(url)/translate \\
                      -H 'Content-Type: application/json' \\
                      -d '{"text":"今天天气真好。","target_lang":"English"}'
                    """
                }
            ),
            EndpointGroup(
                title: "POST /v1/chat/completions",
                summary: "OpenAI-compatible subset. Pass target_lang. stream=true is rejected.",
                example: { url in
                    """
                    curl -X POST \(url)/v1/chat/completions \\
                      -H 'Content-Type: application/json' \\
                      -d '{"model":"tencent/Hy-MT2-1.8B","target_lang":"Chinese","messages":[{"role":"user","content":"Hello, world."}]}'
                    """
                }
            ),
            EndpointGroup(
                title: "GET /v1/models",
                summary: "Lists the served model id.",
                example: { "curl \($0)/v1/models" }
            ),
        ]
    }

    private func discoveredModels() -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        let fm = FileManager.default

        func add(_ path: String) {
            let url = URL(fileURLWithPath: path)
            let standardized = url.standardizedFileURL.path
            if !seen.contains(standardized), fm.fileExists(atPath: standardized) {
                seen.insert(standardized)
                out.append(standardized)
            }
        }

        if let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            let root = appSupport.appendingPathComponent("hy-translator/models", isDirectory: true)
            if let children = try? fm.contentsOfDirectory(
                at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
            ) {
                for child in children where (try? child.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
                    add(child.path)
                }
            }
        }
        return out
    }
}
