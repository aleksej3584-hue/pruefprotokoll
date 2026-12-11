import Foundation

/// Layout der Messwerttabelle (Positionen, Schriften, Rahmen) aus einer installierten ETC-Software.
/// Die Daten werden zur Laufzeit aus deren Berichtsvorlage (.rdlc) gelesen und nur lokal zwischengespeichert
/// (~/Library/Application Support/Pruefprotokoll/etc-layout.json). Sie sind bewusst nicht Teil dieses Projekts.
struct ETCTemplate: Codable {
    static let currentVersion = 1
    var version = ETCTemplate.currentVersion
    var quelle = ""
    var stkr: [LayoutItem] = []
    var bm: [LayoutItem] = []
    var tables: [String: [Double]] = [:]
}

enum ETCLayout {
    static let programName = "Electric Testing Center"
    static let reportDir = ["Protocol", "Reports", "de"]
    static let stkrFile = "report_Profitest_SII_STKR_de.rdlc"
    static let bmFile = "report_Profitest_SII_BM_de.rdlc"

    // MARK: Fundorte

    /// Mögliche Ordner „Electric Testing Center“, eigene Einstellung zuerst
    static func roots() -> [URL] {
        let d = UserDefaults.standard
        var c: [String] = []
        if let own = d.string(forKey: "etc.programm"), !own.isEmpty { c.append(own) }
        if let tr = d.string(forKey: "etc.transfer"), !tr.isEmpty {
            c.append(((tr as NSString).expandingTildeInPath as NSString).appendingPathComponent("../.."))
        }
        c.append(NSHomeDirectory() + "/Desktop/ETC/ETC Windows /Gossen-Metrawatt/" + programName)
        var seen = Set<String>(), out: [URL] = []
        for p in c {
            let u = URL(fileURLWithPath: (p as NSString).expandingTildeInPath, isDirectory: true).standardizedFileURL
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: u.path, isDirectory: &isDir), isDir.boolValue,
                  seen.insert(u.path).inserted else { continue }
            out.append(u)
        }
        return out
    }

    static func find(_ file: String) -> URL? {
        for r in roots() {
            let u = reportDir.reduce(r) { $0.appendingPathComponent($1) }.appendingPathComponent(file)
            if FileManager.default.fileExists(atPath: u.path) { return u }
        }
        return nil
    }

    // MARK: Laden

    static var cacheURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Pruefprotokoll/etc-layout.json")
    }

    nonisolated(unsafe) private static var memo: ETCTemplate?

    /// Layout holen: Zwischenspeicher, sonst aus der ETC-Installation. Ohne beides nil.
    static func load(reload: Bool = false) -> ETCTemplate? {
        if let m = memo, !reload { return m }
        if reload, let t = try? readTemplates() { return store(t) }
        if let d = try? Data(contentsOf: cacheURL), let c = try? JSONDecoder().decode(ETCTemplate.self, from: d),
           c.version == ETCTemplate.currentVersion {
            memo = c; return c
        }
        if !reload, let t = try? readTemplates() { return store(t) }
        return nil
    }

    private static func store(_ t: ETCTemplate) -> ETCTemplate {
        try? FileManager.default.createDirectory(at: cacheURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let d = try? JSONEncoder().encode(t) { try? d.write(to: cacheURL) }
        memo = t
        return t
    }

    static var available: Bool { load() != nil }

    static let missingMessage = "Für das ETC-Protokoll und die ETC-Messwerttabelle wird die Berichtsvorlage einer installierten ETC-Software gebraucht. Sie wurde nicht gefunden. Bitte unter Einstellungen › ETC-Software den Ordner „Electric Testing Center“ angeben."

    struct FormatError: LocalizedError { var errorDescription: String? }

    /// Beide Vorlagen lesen; nil, wenn sie nicht gefunden werden
    static func readTemplates() throws -> ETCTemplate? {
        guard let s = find(stkrFile), let b = find(bmFile) else { return nil }
        let ps = try parse(s), pb = try parse(b)
        let need = ["table1", "table1_rows", "table2", "table2_rows", "Tablix2_rows", "Tablix3_rows", "Tablix4_rows", "Tablix5_rows"]
        guard need.allSatisfy({ !(ps.tables[$0] ?? []).isEmpty }), let t1 = pb.tables["table1"], !t1.isEmpty else {
            throw FormatError(errorDescription: "Die ETC-Berichtsvorlage hat ein unbekanntes Format: \(s.path)")
        }
        var t = ETCTemplate(quelle: s.deletingLastPathComponent().path, stkr: ps.items, bm: pb.items, tables: ps.tables)
        t.tables["table1_bm"] = t1
        return t
    }

    // MARK: RDLC lesen

    private static func num(_ s: String?) -> Double {
        guard let s = s?.trimmingCharacters(in: .whitespaces) else { return 0 }
        let prefix = s.prefix { "0123456789.-+eE".contains($0) }
        return Double(prefix) ?? Double(prefix.dropLast()) ?? 0
    }
    /// Runden wie toFixed (auf die Dezimaldarstellung, nicht auf den Binärwert)
    private static func r(_ v: Double, _ digits: Int) -> Double { Double(String(format: "%.\(digits)f", v)) ?? v }
    private static func kids(_ n: XMLElement?, _ tag: String? = nil) -> [XMLElement] {
        (n?.children ?? []).compactMap { $0 as? XMLElement }.filter { tag == nil || $0.localName == tag }
    }
    private static func kid(_ n: XMLElement?, _ tag: String) -> XMLElement? { kids(n, tag).first }
    private static func txt(_ n: XMLElement?, _ tag: String) -> String {
        (kid(n, tag)?.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Rahmen in der Reihenfolge oben, links, unten, rechts
    private static func borders(_ style: XMLElement?) -> ([Double], [String]) {
        let def = kid(style, "Border")
        var w: [Double] = [], c: [String] = []
        for side in ["TopBorder", "LeftBorder", "BottomBorder", "RightBorder"] {
            let b = kid(style, side)
            func pick(_ t: String) -> String { (b.flatMap { kid($0, t) } != nil) ? txt(b, t) : (def != nil ? txt(def, t) : "") }
            let st = pick("Style"), wd = pick("Width"), col = pick("Color")
            w.append(st.isEmpty || st == "None" ? 0 : (wd.isEmpty ? 1 : num(wd)))
            c.append(col.isEmpty ? "Black" : col)
        }
        return (w, c)
    }

    private static let spaceMark: Character = "\u{E000}"

    static func parse(_ url: URL) throws -> (items: [LayoutItem], tables: [String: [Double]]) {
        // XMLDocument verwirft Textknoten, die nur aus Leerzeichen bestehen (z. B. ein Lauf „ “ zwischen zwei Feldern).
        // Solche Werte vorher durch ein Platzhalterzeichen ersetzen und beim Lesen zurückwandeln.
        var xml = try String(contentsOf: url, encoding: .utf8)
        if xml.hasPrefix("\u{FEFF}") { xml.removeFirst() }
        let ws = try NSRegularExpression(pattern: "(<Value(?:\\s[^>]*)?>)( +)(</Value>)")
        for m in ws.matches(in: xml, range: NSRange(xml.startIndex..., in: xml)).reversed() {
            let r = Range(m.range(at: 2), in: xml)!
            xml.replaceSubrange(r, with: String(repeating: spaceMark, count: xml[r].count))
        }
        let doc = try XMLDocument(xmlString: xml, options: [])
        guard let root = doc.rootElement() else { throw FormatError(errorDescription: "Leere Vorlage: \(url.path)") }
        var items: [LayoutItem] = [], tables: [String: [Double]] = [:]

        func visit(_ n: XMLElement, _ ox: Double, _ oy: Double, _ group: String) {
            let x = ox + num(txt(n, "Left")), y = oy + num(txt(n, "Top"))
            let name = n.attribute(forName: "Name")?.stringValue ?? ""
            let g = group.isEmpty ? name : group
            let style = kid(n, "Style")
            var it = LayoutItem(kind: .rect)
            it.group = g; it.name = name
            it.x = r(x, 4); it.y = r(y, 4); it.w = r(num(txt(n, "Width")), 4); it.h = r(num(txt(n, "Height")), 4)
            it.bg = style.map { txt($0, "BackgroundColor") } ?? ""
            (it.border, it.borderColor) = borders(style)
            switch n.localName {
            case "Rectangle":
                items.append(it)
                for c in kids(kid(n, "ReportItems")) { visit(c, x, y, g) }
            case "Line", "Image":
                it.kind = n.localName == "Line" ? .line : .image
                items.append(it)
            case "Tablix":
                let body = kid(n, "TablixBody")
                tables[name] = kids(kid(body, "TablixColumns")).map { r(num(txt($0, "Width")), 5) }
                tables[name + "_rows"] = kids(kid(body, "TablixRows")).map { r(num(txt($0, "Height")), 5) }
                var t = LayoutItem(kind: .table)
                t.group = g; t.name = name; t.x = it.x; t.y = it.y; t.w = it.w; t.h = it.h
                items.append(t)
            case "Textbox":
                let para = kid(kid(n, "Paragraphs"), "Paragraph")
                let runs = kids(kid(para, "TextRuns"))
                let rs = runs.first.flatMap { kid($0, "Style") }
                func sv(_ t: String, _ d: String) -> String { (rs.flatMap { kid($0, t) } != nil) ? txt(rs, t) : d }
                it.kind = .text
                it.value = runs.map { kid($0, "Value")?.stringValue ?? "" }.joined()
                    .replacingOccurrences(of: String(spaceMark), with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
                it.size = num(sv("FontSize", "10pt"))
                it.bold = sv("FontWeight", "") == "Bold"
                it.family = sv("FontFamily", "Arial")
                let align = txt(kid(para, "Style"), "TextAlign")
                it.align = align.isEmpty ? "Left" : align
                let valign = txt(style, "VerticalAlign")
                it.valign = valign.isEmpty ? "Top" : valign
                it.color = sv("Color", "Black")
                it.pad = ["PaddingLeft", "PaddingTop", "PaddingRight", "PaddingBottom"].map { kid(style, $0) != nil ? num(txt(style, $0)) : 0 }
                let wm = txt(style, "WritingMode")
                it.vertical = wm.contains("Rotate") || wm.contains("Vertical")
                items.append(it)
            default: break
            }
        }
        for c in kids(kid(kid(root, "Body"), "ReportItems")) { visit(c, 0, 0, "") }
        if let footer = kid(kid(root, "Page"), "PageFooter") {
            for c in kids(kid(footer, "ReportItems")) { visit(c, 0, 0, "FOOTER") }
        }
        return (items, tables)
    }

    // MARK: Zugriff für den Bericht (leer, solange keine Vorlage geladen ist)

    private static var L: ETCTemplate { load() ?? ETCTemplate() }
    private static func t(_ k: String) -> [Double] { L.tables[k] ?? [] }
    static var stkr: [LayoutItem] { L.stkr }
    static var bm: [LayoutItem] { L.bm }
    static var table1: [Double] { t("table1") }
    static var table1_rows: [Double] { t("table1_rows") }
    static var table1_bm: [Double] { t("table1_bm") }
    static var table2: [Double] { t("table2") }
    static var table2_rows: [Double] { t("table2_rows") }
    static var Tablix2_rows: [Double] { t("Tablix2_rows") }
    static var Tablix3_rows: [Double] { t("Tablix3_rows") }
    static var Tablix4_rows: [Double] { t("Tablix4_rows") }
    static var Tablix5_rows: [Double] { t("Tablix5_rows") }
}
