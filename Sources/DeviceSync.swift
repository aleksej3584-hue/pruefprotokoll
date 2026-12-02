import Foundation

/// Datenaustausch mit dem PROFITEST: Herunterladen (mit Sicherung) und Hochladen im Austauschformat des Geräts.
enum DeviceSync {

    // MARK: Ablage (Transfer/<Gerät>/Receive|Send/Database)

    static var baseDir: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent("Prüfprotokoll/Transfer/Profitest_M", isDirectory: true)
    }
    static var receiveDir: URL { baseDir.appendingPathComponent("Receive/Database", isDirectory: true) }
    static var sendDir: URL { baseDir.appendingPathComponent("Send/Database", isDirectory: true) }

    /// Optional: Transfer-Ordner einer vorhandenen Windows-Installation (Unterordner Transfer/Profitest_M) als
    /// zusätzliche Quelle für Sendedateien. Pfad über `defaults write local.pruefprotokoll etc.transfer <Pfad>`.
    static var etcTransfer: URL {
        let p = UserDefaults.standard.string(forKey: "etc.transfer") ?? ""
        return p.isEmpty ? baseDir : URL(fileURLWithPath: (p as NSString).expandingTildeInPath, isDirectory: true)
    }

    static func fileName(_ id: DeviceLink.Ident) -> String {
        let f = DateFormatter(); f.dateFormat = "dd-MM-yyyy_HH-mm-ss"
        func clean(_ s: String) -> String { s.replacingOccurrences(of: "[^A-Za-z0-9.\\-]", with: "_", options: .regularExpression) }
        return "DB_\(clean(id.orderno))_\(clean(id.serialno))_\(clean(id.firmware))_\(f.string(from: Date())).xml"
    }

    static func save(_ text: String, in dir: URL, name: String, encoding: String.Encoding) throws -> URL {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(name)
        var data = Data()
        if encoding == .utf8 { data.append(contentsOf: [0xEF, 0xBB, 0xBF]) }
        data.append(text.data(using: encoding, allowLossyConversion: true) ?? Data(text.utf8))
        try data.write(to: url, options: .atomic)
        return url
    }

    // MARK: Herunterladen

    struct Download {
        let ident: DeviceLink.Ident
        let file: URL
    }

    /// Geräteinfo und komplette Datenbank (Struktur, Messwerte, Auswahllisten, Sequenzen) holen und speichern
    /// Daten empfangen: Kennung lesen, dann XML:GET:ALL (Struktur, Messwerte, Auswahllisten, Sequenzen, Konfiguration)
    static func download(port: String, log: @escaping (String) -> Void, progress: ((Int) -> Void)? = nil) throws -> Download {
        let ident = try readIdent(port: port, log: log)
        let link = DeviceLink(path: port)
        link.log = log
        try link.open()
        defer { link.close() }
        let xml = try link.receiveXML("XML:GET:ALL", progress: progress)
        // Speichern in Windows-1252, so wie das Gerät liefert
        let url = try save(xml, in: receiveDir, name: fileName(ident), encoding: .windowsCP1252)
        log("Gespeichert: \(url.path)")
        return Download(ident: ident, file: url)
    }

    /// Eigene Verbindung nur für die Kennung
    static func readIdent(port: String, log: @escaping (String) -> Void) throws -> DeviceLink.Ident {
        let link = DeviceLink(path: port)
        link.log = log
        try link.open()
        defer { link.close() }
        let ident = try link.readIdent()
        log("Gerät: \(ident.summary)")
        guard ident.type.uppercased().contains("PROFITEST") else {
            throw DeviceLink.LinkError.io("Angeschlossen ist „\(ident.type)“ – diese App unterstützt den PROFITEST M (MBASE/MTECH/MPRO/MXTRA).")
        }
        return ident
    }

    // MARK: Regeln je Gerät (Bestellnummern, Firmware)

    static func version(_ s: String) -> [Int] { s.split(separator: ".").map { Int($0) ?? 0 } + [0, 0, 0] }
    static func less(_ a: String, _ b: String) -> Bool {
        let x = version(a), y = version(b)
        for i in 0..<3 where x[i] != y[i] { return x[i] < y[i] }
        return false
    }
    static let mtech = ["M520O", "M520M", "M520O-Y"], mxtraOld = ["M520N", "M520P", "M520P-Y"]
    static let xtraFamily = ["M520P", "M520N", "M520R", "M520S", "M520T", "M520U", "M520V"]

    /// Senden erlaubt? (MTECH ab 2.17, MXTRA ab 1.11; Struktur mit Messwerten ab 1.01)
    static func sendingAllowed(_ i: DeviceLink.Ident, withMeasurements: Bool) -> String? {
        if mtech.contains(i.orderno) && less(i.firmware, "2.17") { return "Senden erst ab Firmware 2.17 möglich (Gerät: \(i.firmware))." }
        if mxtraOld.contains(i.orderno) && less(i.firmware, "1.11") { return "Senden erst ab Firmware 1.11 möglich (Gerät: \(i.firmware))." }
        if withMeasurements && less(i.firmware, "01.01.00") { return "Struktur mit Messwerten erst ab Firmware 01.01.00." }
        return nil
    }

    /// Gewählte Einträge der Auswahllisten nachträglich setzen (nur ältere Firmware)
    static func shouldSetListIndices(_ i: DeviceLink.Ident) -> Bool {
        if ["M520O", "M520M"].contains(i.orderno) && less(i.firmware, "2.19.3") { return true }
        if xtraFamily.contains(i.orderno) { return less(i.firmware, "1.14.13") }
        return false
    }

    static func canSendSequences(_ i: DeviceLink.Ident) -> Bool {
        ["M520P", "M520N", "M520R", "M520S", "M520U", "M520V"].contains(i.orderno)
    }

    // MARK: Hochladen

    /// Letzte erfolgreich gesendete Datei als Vorlage für CONFIG/Sequenzen
    static func sendTemplate() -> URL? {
        let dirs = [sendDir, etcTransfer.appendingPathComponent("Send/Database")]
        let files = dirs.flatMap { d in
            ((try? FileManager.default.contentsOfDirectory(at: d, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [])
                .filter { $0.pathExtension.lowercased() == "xml" }
        }
        return files.max {
            let a = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let b = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return a < b
        }
    }

    enum BuildError: LocalizedError {
        case noTemplate, sequencesDiffer([String], [String]), badBackup
        var errorDescription: String? {
            switch self {
            case .noTemplate:
                return "Keine Vorlage für das Sendeformat gefunden (eine von ETC gesendete Datei unter Transfer/Profitest_M/Send/Database)."
            case .sequencesDiffer(let dev, let tpl):
                return "Die Prüfsequenzen im Gerät (\(dev.joined(separator: ", "))) weichen von der Vorlage ab (\(tpl.joined(separator: ", "))). Hochladen abgebrochen, damit keine Sequenzen verloren gehen."
            case .badBackup:
                return "Die Sicherung vom Gerät ist unvollständig. Hochladen abgebrochen."
            }
        }
    }

    /// Sendedatei im Austauschformat des Geräts erzeugen.
    /// - Struktur: aus der App (ohne Messwerte)
    /// - TESTDEVICE, Datenbank-Kopf, editierbare Auswahllisten: aus der frischen Sicherung des Geräts
    /// - CONFIG, Sequenzen: aus der Vorlage (bewährte Sendedatei), Sequenzen nur wenn identisch mit dem Gerät
    static func buildSendFile(customers: [Node], backup: URL, template: URL,
                              includeMeasurements: Bool = false, holdSequences: Bool = true) throws -> String {
        try buildSendFileReport(customers: customers, backup: backup, template: template,
                                includeMeasurements: includeMeasurements, holdSequences: holdSequences).text
    }

    /// Wie buildSendFile, liefert zusätzlich Hinweise auf Werte, die das Gerät nicht in seinen Listen hat
    static func buildSendFileReport(customers: [Node], backup: URL, template: URL,
                                    includeMeasurements: Bool = false, holdSequences: Bool = true) throws
        -> (text: String, warnings: [String], added: [String]) {
        let dev = try XMLDocument(contentsOf: backup, options: [])
        let tpl = try XMLDocument(contentsOf: template, options: [])
        guard let dRoot = dev.rootElement(), let tRoot = tpl.rootElement(),
              let dDB = dRoot.elements(forName: "DATABASE").first else { throw BuildError.badBackup }

        // Sequenzen müssen übereinstimmen (Gerät behält sonst nicht seine Sequenzen)
        func seqNames(_ r: XMLElement) -> [String] {
            (r.elements(forName: "SEQUENCES").first?.elements(forName: "SEQUENCE") ?? []).map {
                $0.attribute(forName: "txt")?.stringValue ?? ""
            }
        }
        let devSeq = seqNames(dRoot), tplSeq = seqNames(tRoot)
        if holdSequences && devSeq != tplSeq && !devSeq.isEmpty { throw BuildError.sequencesDiffer(devSeq, tplSeq) }

        let root = XMLElement(name: "PROFITEST_M")
        let df = DateFormatter(); df.dateFormat = "dd.MM.yyyy HH:mm:ss"
        for (k, v) in [("version", ""), ("date", df.string(from: Date())), ("language", "German"), ("country", ""),
                       ("etcversion", "01.50.00")] {
            root.addAttribute(XMLNode.attribute(withName: k, stringValue: v) as! XMLNode)
        }

        // TESTDEVICE in der üblichen Reihenfolge
        if let td = dRoot.elements(forName: "TESTDEVICE").first {
            let e = XMLElement(name: "TESTDEVICE")
            for k in ["manufacturer", "type", "orderno", "serialno", "firmware", "hardware", "calibdate", "protocol",
                      "adjustmentdate", "recalibdate", "xml"] {
                e.addAttribute(XMLNode.attribute(withName: k, stringValue: td.attribute(forName: k)?.stringValue ?? "") as! XMLNode)
            }
            root.addChild(e)
        }
        for name in ["TESTDEVICELIST", "CONFIG"] {
            if let e = tRoot.elements(forName: name).first?.copy() as? XMLElement { root.addChild(e) }
        }

        // Auswahllisten: nur die editierbaren aus dem Gerät, Sequenzlisten aus der Vorlage
        let sl = XMLElement(name: "SELECTIONLISTS")
        for k in ["version", "level", "size", "language", "country"] {
            sl.addAttribute(XMLNode.attribute(withName: k, stringValue: "") as! XMLNode)
        }
        var lists: [(Int, XMLElement)] = []
        let devLists = dRoot.elements(forName: "SELECTIONLISTS").first?.elements(forName: "SELECTIONLIST") ?? []
        for l in devLists where l.attribute(forName: "editable")?.stringValue?.lowercased() == "true" {
            let c = l.copy() as! XMLElement
            c.attribute(forName: "editable")?.stringValue = "True"
            SelectionLists.apply(to: c)
            lists.append((Int(l.attribute(forName: "id")?.stringValue ?? "") ?? 0, c))
        }
        let have = Set(lists.map { $0.0 })
        let tplLists = tRoot.elements(forName: "SELECTIONLISTS").first?.elements(forName: "SELECTIONLIST") ?? []
        for l in tplLists {
            let id = Int(l.attribute(forName: "id")?.stringValue ?? "") ?? 0
            let txt = l.attribute(forName: "txt")?.stringValue ?? ""
            if !have.contains(id), txt.hasPrefix("Sequenz") { lists.append((id, l.copy() as! XMLElement)) }
        }
        for (_, l) in lists.sorted(by: { $0.0 < $1.0 }) { sl.addChild(l) }
        root.addChild(sl)

        // Datenbank
        let dbAttrs = (dDB.attributes ?? []).map { ($0.name ?? "", $0.stringValue ?? "") }
        let db = ETCFormat.databaseElement(customers: customers, attrs: dbAttrs, includeRecords: includeMeasurements)
        for case let c as XMLElement in db.children ?? [] { restrictToDevice(c) }
        let (warnings, added) = harmonize(db: db, lists: sl)
        root.addChild(db)

        if holdSequences, let seq = tRoot.elements(forName: "SEQUENCES").first?.copy() as? XMLElement { root.addChild(seq) }
        else { root.addChild(XMLElement(name: "SEQUENCES")) }
        root.addChild(XMLElement(name: "METADATA"))

        var out = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\r\n"
        serialize(root, indent: 0, into: &out)
        return (out, warnings, added)
    }

    /// Werte an die Listen des Geräts angleichen: Schreibweise des Geräts übernehmen, fehlende Leitungsarten
    /// und Betriebsmittel in die Geräteliste aufnehmen, alles andere als Hinweis melden
    static func harmonize(db: XMLElement, lists sl: XMLElement) -> (warnings: [String], added: [String]) {
        var byID: [String: XMLElement] = [:]
        for l in sl.elements(forName: "SELECTIONLIST") { byID[l.attribute(forName: "id")?.stringValue ?? ""] = l }
        func items(_ l: XMLElement) -> [String] { l.elements(forName: "LISTITEM").map { $0.attribute(forName: "txt")?.stringValue ?? "" } }
        var warnings: [String] = [], added: [String] = []
        func walk(_ e: XMLElement) {
            for c in Catalog.checks where c.tag == e.name {
                guard let a = e.attribute(forName: c.attr), let v = a.stringValue, !v.isEmpty, let list = byID[c.list] else { continue }
                if let t = Catalog.deviceText(v, in: items(list)) { a.stringValue = t; continue }
                let maxCount = Int(list.attribute(forName: "max")?.stringValue ?? "") ?? 0
                let count = list.elements(forName: "LISTITEM").count
                if Catalog.extendable.contains(c.list) && count < maxCount {
                    let ids = list.elements(forName: "LISTITEM").compactMap { $0.attribute(forName: "id")?.stringValue }
                    let width = ids.first?.count ?? 1
                    var next = String((ids.compactMap { Int($0) }.max() ?? 0) + 1)
                    if c.list == "0" || c.list == "11" {
                        // IΔN (Kennung = mA-Wert, Text „1000mA“) und Aderanzahl (Kennung = Text)
                        let num = Int(v.trimmingCharacters(in: CharacterSet.decimalDigits.inverted)) ?? -1
                        guard num > 0, !ids.contains(String(num)) else {
                            let w = "\(c.label) „\(v)“ (\(e.attribute(forName: "txt")?.stringValue ?? ""))"
                            if !warnings.contains(w) { warnings.append(w) }
                            continue
                        }
                        next = String(num)
                        if c.list == "0" { a.stringValue = "\(num)mA" }
                    }
                    if c.list == "10" {
                        // Querschnitt: Kennung = Wert × 10 (1.5 → 15, 95 → 950); nur ganzzahlige Kennungen möglich
                        let num = Double(v.replacingOccurrences(of: ",", with: ".")) ?? -1
                        let idv = num * 10
                        guard num > 0, idv == idv.rounded(), !ids.contains(String(Int(idv))) else {
                            let w = "\(c.label) „\(v)“ (\(e.attribute(forName: "txt")?.stringValue ?? ""))"
                            if !warnings.contains(w) { warnings.append(w) }
                            continue
                        }
                        next = String(Int(idv))
                    }
                    let item = XMLElement(name: "LISTITEM")
                    let txtMax = Int(list.attribute(forName: "txtsize")?.stringValue ?? "") ?? 63
                    item.addAttribute(XMLNode.attribute(withName: "id", stringValue: String(repeating: "0", count: max(0, width - next.count)) + next) as! XMLNode)
                    item.addAttribute(XMLNode.attribute(withName: "txt", stringValue: String((a.stringValue ?? v).prefix(txtMax))) as! XMLNode)
                    list.addChild(item)
                    list.attribute(forName: "count")?.stringValue = "\(count + 1)"
                    added.append("\(c.label): \(v)")
                } else {
                    let obj = e.attribute(forName: "txt")?.stringValue ?? ""
                    let w = "\(c.label) „\(v)“ (\(obj))"
                    if !warnings.contains(w) { warnings.append(w) }
                }
            }
            for case let k as XMLElement in e.children ?? [] { walk(k) }
        }
        for case let c as XMLElement in db.children ?? [] { walk(c) }
        return (warnings, added)
    }

    /// Vorab prüfen (mit den zuletzt geholten Gerätedaten), ob alle Werte ins Gerät passen
    static func precheck(customers: [Node]) -> (warnings: [String], added: [String])? {
        guard let dev = SelectionLists.latestDeviceFile(), let tpl = sendTemplate(),
              let r = try? buildSendFileReport(customers: customers, backup: dev, template: tpl, holdSequences: false) else { return nil }
        return (r.warnings, r.added)
    }

    /// Nur die Attribute, die der PROFITEST M kennt, in der üblichen Reihenfolge
    static let deviceAttributes: [String: [String]] = [
        "RCD": ["dbno", "id", "txt", "nominalcurrent", "nominalfaultcurrent", "type", "characteristic"],
        "CIRCUIT": ["dbno", "id", "txt", "typeofconduction", "numberofconduction", "crosssection", "characteristic", "nominalcurrent"],
        "ELECTRICALEQUIPMENT": ["dbno", "id", "txt", "type", "typeofconduction", "numberofconduction", "location", "crosssection"],
    ]

    static func restrictToDevice(_ e: XMLElement) {
        if RawElement.isRecord(e.name ?? "") { return }   // Messungen unverändert lassen
        let keys = deviceAttributes[e.name ?? ""] ?? ["dbno", "id", "txt"]
        let old = Dictionary((e.attributes ?? []).map { ($0.name ?? "", $0.stringValue ?? "") }, uniquingKeysWith: { a, _ in a })
        e.attributes = keys.map { XMLNode.attribute(withName: $0, stringValue: old[$0] ?? "") as! XMLNode }
        for case let c as XMLElement in e.children ?? [] { restrictToDevice(c) }
    }

    /// Ausgabe: zwei Leerzeichen Einrückung, ein Element je Zeile, "<X a="b" />"
    static func serialize(_ e: XMLElement, indent: Int, into out: inout String) {
        func esc(_ s: String) -> String {
            var r = ""
            for c in s {
                switch c {
                case "&": r += "&amp;"
                case "<": r += "&lt;"
                case ">": r += "&gt;"
                case "\"": r += "&quot;"
                case "\n": r += "&#xA;"
                case "\r": r += "&#xD;"
                case "\t": r += "&#x9;"
                default: r.append(c)
                }
            }
            return r
        }
        let pad = String(repeating: " ", count: indent)
        var line = pad + "<" + (e.name ?? "")
        for a in e.attributes ?? [] { line += " \(a.name ?? "")=\"\(esc(a.stringValue ?? ""))\"" }
        let kids = (e.children ?? []).compactMap { $0 as? XMLElement }
        let text = (e.children ?? []).filter { $0.kind == .text }.compactMap { $0.stringValue }.joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if kids.isEmpty && text.isEmpty {
            out += line + " />\r\n"
        } else if kids.isEmpty {
            out += line + ">" + esc(text) + "</\(e.name ?? "")>\r\n"
        } else {
            out += line + ">\r\n"
            for k in kids { serialize(k, indent: indent + 2, into: &out) }
            out += pad + "</\(e.name ?? "")>\r\n"
        }
    }

    /// Prüfsequenzen vom Gerät sichern
    static func downloadSequences(port: String, log: @escaping (String) -> Void) throws -> URL {
        let link = DeviceLink(path: port)
        link.log = log
        try link.open()
        defer { link.close() }
        let ident = try link.readIdent()
        let xml = try link.receiveXML("XML:GET:SEQUENCES")
        let dir = baseDir.appendingPathComponent("Receive/Sequences", isDirectory: true)
        let url = try save(xml, in: dir, name: "SEQ" + fileName(ident).dropFirst(2), encoding: .windowsCP1252)
        log("Sequenzen gespeichert: \(url.lastPathComponent)")
        return url
    }

    struct UploadResult { let backup: URL; let sent: URL }

    /// Ablauf „Struktur senden“ / „Struktur und Messwerte senden“:
    /// Kennung → Firmware prüfen → (Sicherung) → Textmodus → Sprache → XML:SET:DATABASE mit Quittung →
    /// Datei erzeugen → XML:SET:DATABASE + Datei zeilenweise → ggf. Auswahllisten-Indizes setzen
    static func upload(customers: [Node], port: String, withMeasurements: Bool = false, log: @escaping (String) -> Void,
                       progress: ((Double) -> Void)? = nil) throws -> UploadResult {
        guard let template = sendTemplate() else { throw BuildError.noTemplate }
        log("Vorlage: \(template.lastPathComponent)")
        let ident = try readIdent(port: port, log: log)
        if let why = sendingAllowed(ident, withMeasurements: withMeasurements) { throw DeviceLink.LinkError.io(why) }

        // zusätzlich: vollständige Sicherung, bevor das Gerät überschrieben wird
        let backup = try download(port: port, log: log)
        log("Sicherung vor dem Schreiben: \(backup.file.lastPathComponent)")

        let report = try buildSendFileReport(customers: customers, backup: backup.file, template: template,
                                             includeMeasurements: withMeasurements, holdSequences: canSendSequences(ident))
        let text = report.text
        for a in report.added { log("Neu in der Geräteliste: \(a)") }
        for w in report.warnings { log("Hinweis – Gerät kennt diesen Wert nicht: \(w)") }
        let sent = try save(text, in: sendDir, name: fileName(ident), encoding: .utf8)

        let prep = DeviceLink(path: port)
        prep.log = log
        try prep.open()
        try prep.setTextMode()
        log("Sprache im Gerät: \(prep.readCulture())")
        try prep.announceDatabaseTransfer()
        prep.close()

        let link = DeviceLink(path: port)
        link.log = log
        try link.open()
        try link.sendDatabase(text, progress: progress)
        link.close()
        log("Geschrieben: \(sent.lastPathComponent)")

        if shouldSetListIndices(ident), let doc = try? XMLDocument(contentsOf: backup.file, options: []) {
            let sl = DeviceLink(path: port)
            sl.log = log
            try sl.open()
            defer { sl.close() }
            for l in doc.rootElement()?.elements(forName: "SELECTIONLISTS").first?.elements(forName: "SELECTIONLIST") ?? []
            where l.attribute(forName: "editable")?.stringValue?.lowercased() == "true" {
                let id = l.attribute(forName: "id")?.stringValue ?? ""
                if id == "54" || id == "15" { continue }
                try? sl.setSelectionIndex(list: id, index: l.attribute(forName: "selected")?.stringValue ?? "0")
            }
        }
        return UploadResult(backup: backup.file, sent: sent)
    }
}
