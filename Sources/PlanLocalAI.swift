import Foundation
import AppKit

// MARK: - Lokales KI-Modell über Ollama (kostenlos, läuft auf dem Mac)

enum PlanOllama {
    static var model: String {
        let m = UserDefaults.standard.string(forKey: "plan.ollamaModel") ?? ""
        return m.isEmpty ? "qwen3-vl:8b" : m
    }
    static let base = URL(string: "http://127.0.0.1:11434")!

    /// Läuft Ollama, und ist das Modell geladen?
    static func status() async -> (running: Bool, hasModel: Bool) {
        var req = URLRequest(url: base.appendingPathComponent("api/tags")); req.timeoutInterval = 2
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return (false, false) }
        let names = (json["models"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String }
        let want = model.contains(":") ? model : model + ":latest"
        return (true, names.contains(want) || names.contains(model))
    }

    // MARK: Ollama nur laufen lassen, solange die App offen ist (Akku)

    private static var server: Process?

    static var executable: String? {
        ["/opt/homebrew/bin/ollama", "/usr/local/bin/ollama", "/Applications/Ollama.app/Contents/Resources/ollama"]
            .first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// Ollama starten, falls es nicht schon läuft; beim Beenden der App wird es wieder gestoppt
    @MainActor static func ensureRunning() async throws {
        if await status().running { return }
        guard let exe = executable else {
            throw PlanAI.Failure(errorDescription: "Ollama ist nicht installiert (Einrichtung: Einstellungen › Erkennung).")
        }
        if server == nil || server?.isRunning == false {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: exe)
            p.arguments = ["serve"]
            var env = ProcessInfo.processInfo.environment
            env["OLLAMA_HOST"] = "127.0.0.1:11434"
            env["OLLAMA_KEEP_ALIVE"] = "2m"          // Modell nach 2 Minuten Leerlauf aus dem Speicher
            env["OLLAMA_FLASH_ATTENTION"] = "1"
            p.environment = env
            p.standardOutput = FileHandle.nullDevice
            p.standardError = FileHandle.nullDevice
            try p.run()
            server = p
            NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: nil) { _ in
                stopServer()
            }
        }
        for _ in 0..<40 {   // bis zu 10 s warten
            if await status().running { return }
            try await Task.sleep(nanoseconds: 250_000_000)
        }
        throw PlanAI.Failure(errorDescription: "Ollama ließ sich nicht starten.")
    }

    /// nur den von der App gestarteten Ollama-Prozess beenden
    static func stopServer() {
        if let p = server, p.isRunning { p.terminate(); p.waitUntilExit() }
        server = nil
    }

    static func recognize(jpeg: Data, extra: String) async throws -> PlanProposal {
        try await ensureRunning()
        let st = await status()
        guard st.running else { throw PlanAI.Failure(errorDescription: "Ollama läuft nicht.") }
        guard st.hasModel else { throw PlanAI.Failure(errorDescription: "Modell \(model) fehlt. Im Terminal: ollama pull \(model)") }
        var text = "Lies den Verteiler aus und antworte nur mit JSON im vorgegebenen Format."
        if !extra.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { text += "\nHinweis des Elektrikers: \(extra)" }
        let body: [String: Any] = [
            "model": model,
            "stream": false,
            "keep_alive": "2m",
            "format": PlanAI.schema,
            "options": ["temperature": 0, "num_ctx": 16384],
            "messages": [
                ["role": "system", "content": PlanAI.prompt],
                ["role": "user", "content": text, "images": [jpeg.base64EncodedString()]],
            ],
        ]
        var req = URLRequest(url: base.appendingPathComponent("api/chat"))
        req.httpMethod = "POST"
        req.timeoutInterval = 900
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await URLSession.shared.data(for: req)
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else {
            throw PlanAI.Failure(errorDescription: "Ollama-Fehler: \(json["error"] as? String ?? String(data: data, encoding: .utf8) ?? "")")
        }
        guard let content = (json["message"] as? [String: Any])?["content"] as? String,
              let d = content.data(using: .utf8) else { throw PlanAI.Failure(errorDescription: "Keine Antwort vom lokalen Modell.") }
        do {
            var p = try JSONDecoder().decode(PlanProposal.self, from: d)
            p.normalize()
            p.hinweise.insert("Erkannt mit dem lokalen Modell \(model) – bitte alle Werte prüfen.", at: 0)
            return p
        } catch {
            throw PlanAI.Failure(errorDescription: "Antwort des lokalen Modells nicht lesbar. Bitte erneut versuchen.")
        }
    }
}
