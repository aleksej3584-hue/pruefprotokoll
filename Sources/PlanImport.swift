import Foundation
import AppKit
import PDFKit
import Vision
import Security

// MARK: - Vorschlag (Ergebnis der Erkennung, wird vor der Übernahme geprüft)

struct ProposedFeed: Codable, Equatable {
    var vorhanden = false
    var leitung = "", adern = "", querschnitt = "", pe = "", char = "", inenn = ""
}

struct ProposedRCD: Codable, Identifiable, Equatable {
    var id = UUID()
    var bezeichnung = "", typ = "", idn = "", inenn = "", art = "", pole = ""
    var unsicher = false
    var uebernehmen = true
    /// Lage im Bild (0…1, oben links) – nur bei Texterkennung, für die Symbolprüfung
    var box: CGRect? = nil
    var seite = 0
    enum CodingKeys: String, CodingKey { case bezeichnung, typ, idn, inenn, art, pole, unsicher }
}

struct ProposedCircuit: Codable, Identifiable, Equatable {
    var id = UUID()
    var nr = "", bezeichnung = "", char = "", inenn = "", leitung = "", adern = "", querschnitt = ""
    /// Index des FI in `rcds`, −1 = direkt am Verteiler
    var fi = -1
    var unsicher = false
    var uebernehmen = true
    enum CodingKeys: String, CodingKey { case nr, bezeichnung, char, inenn, leitung, adern, querschnitt, fi, unsicher }
}

struct PlanProposal: Codable, Equatable {
    var zuleitung = ProposedFeed()
    var rcds: [ProposedRCD] = []
    var stromkreise: [ProposedCircuit] = []
    var hinweise: [String] = []

    var isEmpty: Bool { !zuleitung.vorhanden && rcds.isEmpty && stromkreise.isEmpty }

    /// Werte auf die Schreibweise der Auswahllisten bringen
    mutating func normalize() {
        zuleitung.char = PlanNormalize.char(zuleitung.char)
        zuleitung.inenn = PlanNormalize.pick(zuleitung.inenn, Catalog.nennstrom)
        zuleitung.querschnitt = PlanNormalize.pick(zuleitung.querschnitt, Catalog.querschnitte)
        zuleitung.pe = PlanNormalize.pick(zuleitung.pe, Catalog.querschnitte)
        zuleitung.leitung = PlanNormalize.cable(zuleitung.leitung)
        for i in rcds.indices {
            rcds[i].typ = PlanNormalize.pick(rcds[i].typ.uppercased() == "AC" ? "AC" : rcds[i].typ, Catalog.rcdTyp, numeric: false)
            rcds[i].idn = PlanNormalize.idn(rcds[i].idn)
            rcds[i].inenn = PlanNormalize.pick(rcds[i].inenn, Catalog.rcdIn)
            rcds[i].art = PlanNormalize.pick(rcds[i].art, Catalog.rcdArt, numeric: false)
        }
        for i in stromkreise.indices {
            stromkreise[i].char = PlanNormalize.char(stromkreise[i].char)
            stromkreise[i].inenn = PlanNormalize.pick(stromkreise[i].inenn, Catalog.nennstrom)
            stromkreise[i].querschnitt = PlanNormalize.pick(stromkreise[i].querschnitt, Catalog.querschnitte)
            stromkreise[i].leitung = PlanNormalize.cable(stromkreise[i].leitung)
            if stromkreise[i].fi >= rcds.count { stromkreise[i].fi = -1 }
        }
    }
}

enum PlanNormalize {
    static func number(_ s: String) -> Double? {
        let t = s.replacingOccurrences(of: ",", with: ".")
        guard let r = t.range(of: #"\d+(\.\d+)?"#, options: .regularExpression) else { return nil }
        return Double(t[r])
    }

    /// Wert aus einer Liste wählen (Zahl gleichsetzen: "16A" = "16", "4" = "4,0"); sonst unverändert lassen
    static func pick(_ v: String, _ list: [String], numeric: Bool = true) -> String {
        let s = v.trimmingCharacters(in: .whitespaces)
        if s.isEmpty || list.contains(s) { return s }
        if let hit = list.first(where: { $0.caseInsensitiveCompare(s) == .orderedSame }) { return hit }
        if numeric, let n = number(s), let hit = list.first(where: { number($0) == n }) { return hit }
        return s
    }

    static func char(_ v: String) -> String {
        let s = v.trimmingCharacters(in: .whitespaces)
        switch s.uppercased() {
        case "B", "L", "B/L": return "B/L"
        case "C", "G", "C/G": return "C/G"
        case "GG", "GL", "GL/GG", "NH", "NEOZED", "DIAZED": return "gL/gG <5s"
        default: return pick(s, Catalog.charakteristik, numeric: false)
        }
    }

    static func idn(_ v: String) -> String {
        let s = v.lowercased().replacingOccurrences(of: " ", with: "")
        guard let n = number(s) else { return v }
        // "0,03A" → 30 mA
        let ma = (s.contains("ma") || n >= 1) ? n : n * 1000
        return pick(String(Int(ma.rounded())), Catalog.rcdIdn)
    }

    static func cable(_ v: String) -> String {
        let s = v.trimmingCharacters(in: .whitespaces)
        if s.isEmpty { return s }
        let key = s.uppercased().replacingOccurrences(of: " ", with: "")
        if let hit = Catalog.leitungsarten.first(where: { $0.uppercased().replacingOccurrences(of: " ", with: "") == key }) { return hit }
        if key == "NYM" { return "NYM-J" }
        if key == "NYY" { return "NYY-J" }
        return s
    }
}

// MARK: - Übernahme in den Verteiler

extension Store {
    enum PlanMode: String, CaseIterable, Identifiable { case add = "Ergänzen", replace = "Vorhandene FI und Stromkreise ersetzen"; var id: String { rawValue } }

    /// Vorschlag in den Verteiler schreiben. Leere Felder behalten die Standardwerte.
    func apply(_ p: PlanProposal, to verteilerID: UUID, mode: PlanMode) {
        guard let v = node(verteilerID) else { return }
        func isZul(_ n: Node) -> Bool { n.kind == .stromkreis && n.name.lowercased().hasPrefix("zuleitung") }

        if mode == .replace {
            for c in v.children where (c.kind == .rcd || c.kind == .stromkreis) && !isZul(c) { delete(c.id) }
        }

        func set(_ id: UUID, _ values: [String: String]) {
            update(id) { n in for (k, val) in values where !val.trimmingCharacters(in: .whitespaces).isEmpty { n.props[k] = val } }
        }

        if p.zuleitung.vorhanden {
            let z: UUID
            if let existing = node(verteilerID)?.children.first(where: isZul) { z = existing.id }
            else {
                z = add(.stromkreis, to: verteilerID)
                update(z) { $0.name = "Zuleitung"; $0.props["nr"] = "0" }
                update(verteilerID) { v in
                    if let i = v.children.firstIndex(where: { $0.id == z }) { let n = v.children.remove(at: i); v.children.insert(n, at: 0) }
                }
            }
            set(z, ["leitung": p.zuleitung.leitung, "adern": p.zuleitung.adern, "querschnitt": p.zuleitung.querschnitt,
                    "pe": p.zuleitung.pe, "char": p.zuleitung.char, "inenn": p.zuleitung.inenn])
        }

        var rcdIDs: [Int: UUID] = [:]
        for (i, r) in p.rcds.enumerated() where r.uebernehmen {
            let id = add(.rcd, to: verteilerID)
            if !r.bezeichnung.isEmpty { update(id) { $0.name = r.bezeichnung } }
            set(id, ["typ": r.typ, "idn": r.idn, "inenn": r.inenn, "art": r.art, "pole": r.pole])
            rcdIDs[i] = id
        }
        for c in p.stromkreise where c.uebernehmen {
            let parent = rcdIDs[c.fi] ?? verteilerID
            let id = add(.stromkreis, to: parent)
            if !c.bezeichnung.isEmpty { update(id) { $0.name = c.bezeichnung } }
            set(id, ["nr": c.nr, "char": c.char, "inenn": c.inenn, "leitung": c.leitung, "adern": c.adern, "querschnitt": c.querschnitt])
        }
    }
}

// MARK: - Eingabedatei vorbereiten

enum PlanSource {
    /// Bild für die Erkennung verkleinern (lange Kante max. `maxEdge`) und als JPEG liefern
    static func jpeg(_ image: NSImage, maxEdge: CGFloat = 2400) -> Data? {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let w = CGFloat(cg.width), h = CGFloat(cg.height)
        let scale = min(1, maxEdge / max(w, h))
        let size = NSSize(width: (w * scale).rounded(), height: (h * scale).rounded())
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor.white.setFill(); NSRect(origin: .zero, size: size).fill()
        NSGraphicsContext.current?.cgContext.draw(cg, in: CGRect(origin: .zero, size: size))
        NSGraphicsContext.restoreGraphicsState()
        var q = 0.85
        var data = rep.representation(using: .jpeg, properties: [.compressionFactor: q])
        while let d = data, d.count > 3_500_000, q > 0.3 { q -= 0.15; data = rep.representation(using: .jpeg, properties: [.compressionFactor: q]) }
        return data
    }

    /// PDF-Seiten als Bilder (für die Texterkennung auf dem Mac)
    static func pdfPages(_ doc: PDFDocument, maxPages: Int = 6) -> [CGImage] {
        var out: [CGImage] = []
        for i in 0..<min(doc.pageCount, maxPages) {
            guard let page = doc.page(at: i) else { continue }
            let box = page.bounds(for: .mediaBox)
            let scale = min(3, 3000 / max(box.width, box.height))
            let size = NSSize(width: box.width * scale, height: box.height * scale)
            let img = page.thumbnail(of: size, for: .mediaBox)
            if let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) { out.append(cg) }
        }
        return out
    }
}

// MARK: - API-Schlüssel im Schlüsselbund

enum PlanKeychain {
    private static let service = "local.pruefprotokoll.claude-api"

    static func load() -> String {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var item: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess, let d = item as? Data else { return "" }
        return String(data: d, encoding: .utf8) ?? ""
    }

    static func save(_ key: String) {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service]
        SecItemDelete(base as CFDictionary)
        let k = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !k.isEmpty else { return }
        var add = base; add[kSecValueData as String] = Data(k.utf8)
        SecItemAdd(add as CFDictionary, nil)
    }
}

// MARK: - Erkennung mit Claude (Bild/PDF → strukturierte Daten)

enum PlanAI {
    static var model: String {
        let m = UserDefaults.standard.string(forKey: "plan.model") ?? ""
        return m.isEmpty ? "claude-opus-5-5" : m
    }

    struct Failure: LocalizedError { let errorDescription: String? }

    static let prompt = """
    Du hilfst einem Elektriker, die Prüfstruktur eines Verteilers für ein Prüfprotokoll nach DIN VDE 0100-600 anzulegen \
    (Prüfsoftware für ein Installationsprüfgerät). Du bekommst ein Foto eines Verteilers (Reiheneinbaugeräte auf \
    Hutschiene, ggf. Beschriftungsstreifen) oder einen Schaltplan/Stromlaufplan/Übersichtsschaltplan.

    Lies daraus ab:
    1. Zuleitung des Verteilers (Leitungsart, Aderzahl, Querschnitt mm², reduzierter PE falls angegeben, Vorsicherung mit \
    Charakteristik und Nennstrom). Nur wenn erkennbar, sonst vorhanden=false.
    2. Alle FI-Schalter/RCDs und FI/LS (RCBO): Bezeichnung (z. B. "-F1" oder Beschriftung), Typ (AC, A, F, B, B+ …; \
    das Typ-A-Symbol ist eine Sinuswelle mit pulsierendem Halbwellensymbol), IΔN in mA (0,03 A = 30), Nennstrom In in A, \
    Art (RCD, RCD Selektiv bei S-Symbol, RCBO bei kombiniertem FI/LS), Polzahl 2 oder 4.
    3. Alle Leitungsschutzschalter/Sicherungen als Stromkreise, von links nach rechts bzw. in Plan-Reihenfolge: \
    Nr. (fortlaufend ab 1 oder die Betriebsmittelkennzeichnung wie F3 → 3), Bezeichnung (Beschriftung, z. B. "Küche Steckdosen"), \
    Charakteristik (B/L, C/G, D, K, Z oder gL/gG …), Nennstrom in A, Leitung (z. B. NYM-J), Aderzahl, Querschnitt (z. B. 1,5). \
    fi = Index (ab 0) des FI in der rcds-Liste, hinter dem der Stromkreis liegt (auf Fotos meist: die LS rechts neben einem FI \
    bis zum nächsten FI, über die Kammschiene verbunden), −1 wenn direkt am Verteiler. \
    Bei einem RCBO: lege ihn als FI an und zusätzlich einen Stromkreis mit fi auf diesen FI.

    Regeln: Erfinde nichts. Was nicht lesbar ist, bleibt ein leerer String. Leitungsdaten stehen auf Fotos meist nicht – dann leer lassen. \
    Setze unsicher=true, wenn du einen Wert erschlossen oder schlecht lesbar gelesen hast. Zahlen deutsch mit Komma (1,5). \
    Nenne in hinweise kurz, was unklar war oder geprüft werden sollte (z. B. "FI-Typ nur am Symbol erkannt").
    """

    static var schema: [String: Any] {
        func str() -> [String: Any] { ["type": "string"] }
        let feed: [String: Any] = [
            "type": "object", "additionalProperties": false,
            "properties": ["vorhanden": ["type": "boolean"], "leitung": str(), "adern": str(), "querschnitt": str(),
                           "pe": str(), "char": str(), "inenn": str()],
            "required": ["vorhanden", "leitung", "adern", "querschnitt", "pe", "char", "inenn"]]
        let rcd: [String: Any] = [
            "type": "object", "additionalProperties": false,
            "properties": ["bezeichnung": str(), "typ": str(), "idn": str(), "inenn": str(), "art": str(), "pole": str(),
                           "unsicher": ["type": "boolean"]],
            "required": ["bezeichnung", "typ", "idn", "inenn", "art", "pole", "unsicher"]]
        let circuit: [String: Any] = [
            "type": "object", "additionalProperties": false,
            "properties": ["nr": str(), "bezeichnung": str(), "char": str(), "inenn": str(), "leitung": str(), "adern": str(),
                           "querschnitt": str(), "fi": ["type": "integer"], "unsicher": ["type": "boolean"]],
            "required": ["nr", "bezeichnung", "char", "inenn", "leitung", "adern", "querschnitt", "fi", "unsicher"]]
        return ["type": "object", "additionalProperties": false,
                "properties": ["zuleitung": feed, "rcds": ["type": "array", "items": rcd],
                               "stromkreise": ["type": "array", "items": circuit],
                               "hinweise": ["type": "array", "items": str()]],
                "required": ["zuleitung", "rcds", "stromkreise", "hinweise"]]
    }

    /// `jpeg` oder `pdf` übergeben
    static func recognize(jpeg: Data?, pdf: Data?, apiKey: String, extra: String) async throws -> PlanProposal {
        var content: [[String: Any]] = []
        if let pdf {
            content.append(["type": "document", "source": ["type": "base64", "media_type": "application/pdf",
                                                           "data": pdf.base64EncodedString()]])
        } else if let jpeg {
            content.append(["type": "image", "source": ["type": "base64", "media_type": "image/jpeg",
                                                        "data": jpeg.base64EncodedString()]])
        }
        var text = "Lies den Verteiler aus und gib das Ergebnis im vorgegebenen JSON-Format zurück."
        if !extra.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { text += "\nHinweis des Elektrikers: \(extra)" }
        content.append(["type": "text", "text": text])

        let body: [String: Any] = [
            "model": model,
            "max_tokens": 16000,
            "system": prompt,
            "fallbacks": "default",
            "output_config": ["effort": "high", "format": ["type": "json_schema", "schema": schema]],
            "messages": [["role": "user", "content": content]],
        ]
        var req = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        req.httpMethod = "POST"
        req.timeoutInterval = 600
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        req.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        req.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
        req.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, resp) = try await URLSession.shared.data(for: req)
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            let msg = ((json["error"] as? [String: Any])?["message"] as? String) ?? String(data: data, encoding: .utf8) ?? ""
            switch status {
            case 401: throw Failure(errorDescription: "API-Schlüssel ungültig (Einstellungen › Erkennung).")
            case 429: throw Failure(errorDescription: "Zu viele Anfragen – bitte kurz warten und erneut versuchen.")
            default: throw Failure(errorDescription: "Claude-Anfrage fehlgeschlagen (\(status)): \(msg)")
            }
        }
        let stop = json["stop_reason"] as? String
        if stop == "refusal" { throw Failure(errorDescription: "Claude hat die Anfrage abgelehnt.") }
        if stop == "max_tokens" { throw Failure(errorDescription: "Antwort war zu lang und wurde abgeschnitten.") }
        let blocks = json["content"] as? [[String: Any]] ?? []
        guard let txt = blocks.first(where: { $0["type"] as? String == "text" })?["text"] as? String,
              let d = txt.data(using: .utf8) else { throw Failure(errorDescription: "Keine verwertbare Antwort erhalten.") }
        var p = try JSONDecoder().decode(PlanProposal.self, from: d)
        p.normalize()
        return p
    }
}

// MARK: - Texterkennung auf dem Mac (ohne Internet, Apple Vision)

enum PlanOCR {
    /// Box in Bildkoordinaten 0…1, Ursprung oben links; `line` = Nummer der erkannten Textzeile
    struct Word { let text: String; let box: CGRect; var line = 0 }

    /// Einzelne Wörter mit eigener Position (eine erkannte Zeile kann mehrere Geräte überspannen)
    static func words(in image: CGImage) throws -> [Word] {
        let req = VNRecognizeTextRequest()
        req.recognitionLevel = .accurate
        req.recognitionLanguages = ["de-DE", "en-US"]
        req.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: image).perform([req])
        let aspect = CGFloat(image.width) / CGFloat(max(1, image.height))
        var out: [Word] = []
        for (n, o) in (req.results ?? []).enumerated() {
            guard let cand = o.topCandidates(1).first else { continue }
            let t = cand.string
            var parts: [(String, CGRect)] = []
            func latin(_ s: String) -> String {
                // Texterkennung liefert bei Aufdrucken manchmal kyrillische Doppelgänger („40А 30тА“)
                let map: [Character: Character] = ["А": "A", "В": "B", "С": "C", "Е": "E", "Н": "H", "К": "K", "М": "M", "О": "O",
                    "Р": "P", "Т": "T", "Х": "X", "З": "3", "а": "a", "е": "e", "о": "o", "р": "p", "с": "c", "у": "y", "х": "x", "т": "m"]
                return String(s.map { map[$0] ?? $0 })
            }
            var idx = t.startIndex
            while idx < t.endIndex {
                guard let start = t[idx...].firstIndex(where: { !$0.isWhitespace }) else { break }
                let end = t[start...].firstIndex(where: { $0.isWhitespace }) ?? t.endIndex
                if let b = try? cand.boundingBox(for: start..<end)?.boundingBox { parts.append((latin(String(t[start..<end])), b)) }
                idx = end
            }
            if parts.isEmpty { parts = [(latin(t), o.boundingBox)] }
            // Teilzeilen: an Lücken größer als ~1,2 Zeichenhöhen trennen (in Pixeln verglichen)
            var line = n * 100
            var lastMax: CGFloat?
            for (w, b) in parts {
                if let lm = lastMax, (b.minX - lm) * aspect > b.height * 1.2 { line += 1 }
                lastMax = b.maxX
                out.append(Word(text: w, box: CGRect(x: b.minX, y: 1 - b.maxY, width: b.width, height: b.height), line: line))
            }
        }
        return out
    }

    /// Wörter einer Teilzeile zusammenfassen
    static func groups(_ words: [Word]) -> [Word] {
        Dictionary(grouping: words, by: \.line).values.map { ws in
            let s = ws.sorted { $0.box.minX < $1.box.minX }
            return Word(text: s.map(\.text).joined(separator: " "), box: s.dropFirst().reduce(s[0].box) { $0.union($1.box) }, line: s[0].line)
        }
    }

    private static func match(_ s: String, _ pattern: String) -> [String]? {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
        return (0..<m.numberOfRanges).map { i in Range(m.range(at: i), in: s).map { String(s[$0]) } ?? "" }
    }

    /// Wörter zu Verteiler-Struktur zusammensetzen (einfache Regeln)
    static func proposal(from pages: [[Word]]) -> PlanProposal {
        var p = PlanProposal()
        p.hinweise.append("Erkannt mit der Texterkennung des Mac (einfache Regeln). FI-Typ (Symbol) und Zuordnung bitte prüfen.")
        for (seite, words) in pages.enumerated() {
            enum Anchor { case ls(char: String, inenn: String), rcd(idn: String, inenn: String, typ: String),
                               rcbo(char: String, inenn: String, idn: String, typ: String) }
            var anchors: [(Word, Anchor)] = []
            var anchorLines = Set<Int>()
            for w in groups(words) {
                let t = w.text.replacingOccurrences(of: "Δ", with: "").replacingOccurrences(of: "∆", with: "")
                let lsHit = match(t, #"(?:^|[\s\-])([BCDKZ])\s?(\d{1,3})(?:\s?A)?\b"#)
                let mAHit = match(t, #"(\d{2,3})\s*mA|0[,.]0?3\s*A|0[,.]3\s*A|0[,.]1\s*A"#)
                if let l = lsHit, let m = mAHit {
                    // FI/LS-Kombination (RCBO), z. B. „B16 30mA“
                    let typ = match(t, #"(?:Typ|Type)\s*(AC|A|F|B\+?)\b"#)?[1] ?? ""
                    anchors.append((w, .rcbo(char: l[1].uppercased(), inenn: l[2], idn: m[1].isEmpty ? m[0] : m[1], typ: typ.uppercased())))
                    anchorLines.insert(w.line)
                } else if let m = mAHit {
                    var idn = m[1]
                    if idn.isEmpty { idn = m[0] }
                    let inn = match(t, #"(?<![\d,.])(\d{2,3})\s*A(?![a-z])"#)?[1] ?? ""
                    let typ = match(t, #"(?:Typ|Type)\s*(AC|A|F|B\+?)\b"#)?[1] ?? ""
                    anchors.append((w, .rcd(idn: idn, inenn: inn, typ: typ.uppercased()))); anchorLines.insert(w.line)
                } else if lsHit != nil {
                    // jedes Wort wie „B16“ ist ein eigenes Gerät (eine Textzeile kann mehrere LS überspannen)
                    let single = words.filter { $0.line == w.line }.compactMap { x -> (Word, Anchor)? in
                        guard let m = match(x.text, #"^-?([BCDKZ])(\d{1,3})A?$"#) else { return nil }
                        return (x, .ls(char: m[1].uppercased(), inenn: m[2]))
                    }
                    if single.isEmpty, let m = lsHit { anchors.append((w, .ls(char: m[1].uppercased(), inenn: m[2]))) }
                    else { anchors.append(contentsOf: single) }
                    anchorLines.insert(w.line)
                }
            }
            guard !anchors.isEmpty else { continue }
            // Reihen (Hutschienen) bilden, dann links → rechts
            let sorted = anchors.sorted { $0.0.box.midY < $1.0.box.midY }
            var rows: [[(Word, Anchor)]] = []
            for a in sorted {
                if let last = rows.last?.last, abs(last.0.box.midY - a.0.box.midY) < max(0.04, a.0.box.height * 2) {
                    rows[rows.count - 1].append(a)
                } else { rows.append([a]) }
            }
            // übrige Wörter (Beschriftung, Leitungsangaben) dem nächsten Gerät in x-Richtung zuordnen
            var extras: [String: [Word]] = [:]
            func key(_ w: Word) -> String { "\(w.box.minX)-\(w.box.minY)" }
            let spacing: CGFloat = {
                let xs = anchors.map { $0.0.box.midX }.sorted()
                let d = zip(xs, xs.dropFirst()).map { $1 - $0 }.filter { $0 > 0.005 }.sorted()
                return d.isEmpty ? 0.1 : d[d.count / 2]
            }()
            for w in words where !anchorLines.contains(w.line) {
                let best = anchors.min { abs($0.0.box.midX - w.box.midX) + 0.3 * abs($0.0.box.midY - w.box.midY)
                    < abs($1.0.box.midX - w.box.midX) + 0.3 * abs($1.0.box.midY - w.box.midY) }
                if let b = best, abs(b.0.box.midX - w.box.midX) < spacing * 0.6 { extras[key(b.0), default: []].append(w) }
            }
            for row in rows {
                var currentRCD = -1
                for (w, a) in row.sorted(by: { $0.0.box.midX < $1.0.box.midX }) {
                    let ex = (extras[key(w)] ?? []).sorted { $0.box.minY < $1.box.minY }
                    var label: [String] = [], leitung = "", adern = "", qs = ""
                    for e in ex {
                        if let m = match(e.text, #"(\d{1,2})\s*[x×X*]\s*(\d{1,3}(?:[,.]\d+)?)"#) { adern = m[1]; qs = m[2] }
                        if let m = match(e.text, #"\b(N[A-Z0-9()]{1,6}-?[JO]?|H0\d[A-Z0-9]*-[FKUR])\b"#) { leitung = m[1] }
                        let plain = e.text.trimmingCharacters(in: .whitespaces)
                        if match(plain, #"^[\d\s.,AVmAx×\-/~]+$"#) == nil, plain.count >= 2, leitung.isEmpty || !plain.contains(leitung) {
                            label.append(plain)
                        }
                    }
                    switch a {
                    case let .rcd(idn, inn0, typ):
                        // Nennstrom steht oft in einer eigenen Zeile über/unter „30mA“
                        let inn = !inn0.isEmpty ? inn0 : (ex.lazy.compactMap { match($0.text, #"^(\d{2,3})\s?A$"#)?[1] }.first ?? "")
                        let pole = match(w.text, #"\b([24])\s?p\b"#)?[1] ?? "4"
                        p.rcds.append(ProposedRCD(bezeichnung: label.joined(separator: " "), typ: typ.isEmpty ? "A" : typ,
                                                  idn: idn, inenn: inn, art: "RCD", pole: pole, unsicher: typ.isEmpty, box: w.box, seite: seite))
                        currentRCD = p.rcds.count - 1
                    case let .rcbo(ch, inn, idn, typ):
                        let name = label.joined(separator: " ")
                        p.rcds.append(ProposedRCD(bezeichnung: name.isEmpty ? "FI/LS \(p.stromkreise.count + 1)" : name,
                                                  typ: typ.isEmpty ? "A" : typ, idn: idn, inenn: inn, art: "RCBO", pole: "2",
                                                  unsicher: true, box: w.box, seite: seite))
                        p.stromkreise.append(ProposedCircuit(nr: "\(p.stromkreise.count + 1)", bezeichnung: name, char: ch, inenn: inn,
                                                             leitung: leitung, adern: adern, querschnitt: qs, fi: p.rcds.count - 1,
                                                             unsicher: name.isEmpty))
                    case let .ls(ch, inn):
                        p.stromkreise.append(ProposedCircuit(nr: "\(p.stromkreise.count + 1)", bezeichnung: label.joined(separator: " "),
                                                             char: ch, inenn: inn, leitung: leitung, adern: adern, querschnitt: qs,
                                                             fi: currentRCD, unsicher: label.isEmpty))
                    }
                }
            }
        }
        p.normalize()
        return p
    }
}
