import Foundation

/// Lesen und Schreiben von ETC-Strukturdateien (.etc, XML).
/// Alle Original-Attribute werden unter "etc.<name>" im Knoten aufbewahrt,
/// damit beim Export nichts verloren geht.
enum ETCFormat {

    // MARK: Zuordnung Elementname ↔ Objekttyp

    static func kind(forTag tag: String) -> NodeKind {
        switch tag {
        case "CUSTOMER": return .kunde
        case "BUILDING": return .gebaeude
        case "DISTRIBUTIONCABINET": return .verteiler
        case "RCD": return .rcd
        case "CIRCUIT", "MACHINE": return .stromkreis
        case "ELECTRICALEQUIPMENT": return .betriebsmittel
        default: return .objekt
        }
    }

    static func tag(for node: Node) -> String {
        if let t = node.props["etc.tag"], !t.isEmpty { return t }
        switch node.kind {
        case .kunde: return "CUSTOMER"
        case .gebaeude: return "BUILDING"
        case .verteiler: return "DISTRIBUTIONCABINET"
        case .rcd: return "RCD"
        case .stromkreis: return "CIRCUIT"
        case .betriebsmittel: return "ELECTRICALEQUIPMENT"
        case .objekt: return "DEFINABLE"
        }
    }

    static let idPrefix: [String: String] = [
        // wie ETC 1.50 (Kennbuchstaben in den Sendedateien zum PROFITEST)
        "CUSTOMER": "C", "BUILDING": "B", "DISTRIBUTIONCABINET": "D", "RCD": "R",
        "CIRCUIT": "E", "ELECTRICALEQUIPMENT": "Q", "MACHINE": "M", "PROPERTY": "L",
        "ROOM": "R", "DEVICE": "G",
    ]

    /// Feld in der App ↔ Attribut in der ETC-Datei, mit Einheit
    struct Map { let key: String; let attr: String; var unit: String = ""; var decimal = false }

    static func maps(for kind: NodeKind) -> [Map] {
        switch kind {
        case .kunde:
            return [Map(key: "adresse", attr: "adress"), Map(key: "plz", attr: "postcode"),
                    Map(key: "ort", attr: "location"), Map(key: "telefon", attr: "phone"),
                    Map(key: "mail", attr: "mail")]
        case .gebaeude:
            return [Map(key: "adresse", attr: "adress"), Map(key: "plz", attr: "postcode"),
                    Map(key: "ort", attr: "location"), Map(key: "spannung", attr: "mainsvoltage", unit: "V"),
                    Map(key: "bemerkung", attr: "notice")]
        case .verteiler:
            return [Map(key: "bemerkung", attr: "notice")]
        case .rcd:
            return [Map(key: "typ", attr: "type"), Map(key: "idn", attr: "nominalfaultcurrent", unit: "mA"),
                    Map(key: "inenn", attr: "nominalcurrent", unit: "A", decimal: true),
                    Map(key: "art", attr: "characteristic")]
        case .stromkreis:
            return [Map(key: "leitung", attr: "typeofconduction"), Map(key: "adern", attr: "numberofconduction"),
                    Map(key: "querschnitt", attr: "crosssection", decimal: true),
                    Map(key: "char", attr: "characteristic"),
                    Map(key: "inenn", attr: "nominalcurrent", unit: "A", decimal: true),
                    Map(key: "bemerkung", attr: "notice")]
        case .betriebsmittel:
            return [Map(key: "typ", attr: "type"), Map(key: "leitung", attr: "typeofconduction"),
                    Map(key: "adern", attr: "numberofconduction"),
                    Map(key: "querschnitt", attr: "crosssection", decimal: true),
                    Map(key: "ort", attr: "location")]
        case .objekt:
            return []
        }
    }

    /// Manche Geräte (z. B. SECUTEST) verwenden andere Attributnamen
    static let alternates: [String: String] = ["adress": "street", "postcode": "zip", "location": "city"]

    static func fromFile(_ v: String, _ m: Map) -> String {
        var s = v.trimmingCharacters(in: .whitespaces)
        if !m.unit.isEmpty, s.hasSuffix(m.unit) { s = String(s.dropLast(m.unit.count)) }
        if m.decimal { s = s.replacingOccurrences(of: ".", with: ",") }
        return s
    }

    static func toFile(_ v: String, _ m: Map) -> String {
        var s = v.trimmingCharacters(in: .whitespaces)
        if s.isEmpty { return "" }
        if m.decimal { s = s.replacingOccurrences(of: ",", with: ".") }
        if !m.unit.isEmpty, !s.hasSuffix(m.unit) { s += m.unit }
        return s
    }

    // MARK: Import

    struct ImportResult {
        var nodes: [Node]
        var device: String
    }

    static func read(_ url: URL) throws -> ImportResult {
        let doc = try XMLDocument(contentsOf: url, options: [])
        guard let root = doc.rootElement() else { throw err("Die Datei enthält kein XML-Wurzelelement.") }
        guard let db = root.elements(forName: "DATABASE").first else {
            throw err("Keine DATABASE in der Datei gefunden – ist das eine ETC-Strukturdatei?")
        }
        // Kopf (Gerät, Konfiguration) für den späteren Export aufheben
        let elems = (root.children ?? []).compactMap { $0 as? XMLElement }
        let dbIndex = elems.firstIndex { $0.name == "DATABASE" } ?? elems.count
        let header = elems[..<dbIndex].map { $0.xmlString }.joined(separator: "\n")
        let footer = elems[(dbIndex + 1)...].map { $0.xmlString }.joined(separator: "\n")
        let rootAttrs = (root.attributes ?? []).map { ($0.name ?? "", $0.stringValue ?? "") }
        let dbAttrs = (db.attributes ?? []).map { ($0.name ?? "", $0.stringValue ?? "") }
        let device = root.elements(forName: "TESTDEVICE").first?.attribute(forName: "type")?.stringValue
            ?? root.name ?? "ETC"

        let tdev = root.elements(forName: "TESTDEVICE").first
        func dev(_ k: String) -> String { tdev?.attribute(forName: k)?.stringValue ?? "" }

        var nodes: [Node] = []
        var loose: [Node] = []      // Objekte ohne Kunde (typisch für Gerätedaten: Verteiler direkt in der Datenbank)
        for case let e as XMLElement in db.children ?? [] {
            if RawElement.isRecord(e.name ?? "") { continue }
            let n = node(from: e)
            if n.kind == .kunde { nodes.append(n) } else { loose.append(n) }
        }
        if !loose.isEmpty {
            var k = Node(kind: .kunde, name: "", props: NodeKind.kunde.defaults, children: loose)
            k.props["etc.synthetic"] = "1"
            let base = url.deletingPathExtension().lastPathComponent
            k.name = loose.count == 1 ? loose[0].name : "Import \(base)"
            nodes.append(k)
        }
        for i in nodes.indices {
            nodes[i].props["etc.root"] = root.name ?? ""
            nodes[i].props["etc.rootattrs"] = encodePairs(rootAttrs)
            nodes[i].props["etc.header"] = header
            nodes[i].props["etc.dbattrs"] = encodePairs(dbAttrs)
            nodes[i].props["etc.footer"] = footer
            // Messgerät und Datum vorbelegen
            if tdev != nil {
                nodes[i].props["messgeraet"] = "\(dev("type")) / Serien-Nr. \(dev("serialno")) (FW \(dev("firmware")))"
                if !dev("recalibdate").isEmpty { nodes[i].props["kalibrierung"] = germanDate(dev("recalibdate")) }
            }
            if (nodes[i].props["protokollnr"] ?? "").isEmpty {
                let f = DateFormatter(); f.dateFormat = "yyyyMMddHHmmss"
                nodes[i].props["protokollnr"] = f.string(from: Date())
            }
            if let d = DeviceData.latestDate(nodes[i]) {
                nodes[i].props["datum"] = d
                nodes[i].props["ende"] = d
                nodes[i].props["beginn"] = DeviceData.earliestDate(nodes[i]) ?? d
            }
            if nodes[i].props["etc.synthetic"] == "1" {
                let serial = dev("serialno")
                nodes[i].name = "Gerätedaten\(serial.isEmpty ? "" : " " + serial)" + (nodes[i].props["ende"].map { " vom \($0)" } ?? "")
            }
        }
        return ImportResult(nodes: nodes, device: device)
    }

    static func node(from e: XMLElement) -> Node {
        let tag = e.name ?? "DEFINABLE"
        let kind = kind(forTag: tag)
        var n = Node(kind: kind, name: e.attribute(forName: "txt")?.stringValue ?? tag)
        n.props["etc.tag"] = tag
        var order: [String] = []
        for a in e.attributes ?? [] {
            guard let k = a.name else { continue }
            order.append(k)
            n.props["etc." + k] = a.stringValue ?? ""
        }
        n.props["etc.order"] = order.joined(separator: ",")
        for m in maps(for: kind) {
            let v = e.attribute(forName: m.attr)?.stringValue
                ?? alternates[m.attr].flatMap { e.attribute(forName: $0)?.stringValue }
            if let v { n.props[m.key] = fromFile(v, m) }
        }
        if kind == .kunde {
            let first = e.attribute(forName: "firstname")?.stringValue ?? ""
            let last = e.attribute(forName: "lastname")?.stringValue ?? ""
            n.props["ansprechpartner"] = "\(first) \(last)".trimmingCharacters(in: .whitespaces)
        }
        if kind == .stromkreis {
            n.props["nr"] = e.attribute(forName: "dbno")?.stringValue
        }
        for c in (e.children ?? []).compactMap({ $0 as? XMLElement }) {
            if RawElement.isRecord(c.name ?? "") { n.records.append(RawElement(c)) }
            else { n.children.append(node(from: c)) }
        }
        DeviceData.fillFields(&n)
        return n
    }

    // MARK: Export

    static func write(customers: [Node], to url: URL) throws {
        let first = customers.first
        let rootName = first?.props["etc.root"].flatMap { $0.isEmpty ? nil : $0 } ?? "PROFITEST_M"
        let root = XMLElement(name: rootName)
        var rootAttrs = decodePairs(first?.props["etc.rootattrs"] ?? "")
        let now = ISO8601DateFormatter.string(from: Date(), timeZone: .current,
                                              formatOptions: [.withFullDate, .withSpaceBetweenDateAndTime, .withTime, .withColonSeparatorInTime])
        if first?.props["etc.root"] == nil {
            rootAttrs = [("version", "01.05.00"), ("date", now), ("language", "ger"), ("country", "DE")]
        } else {
        }
        for (k, v) in rootAttrs { root.addAttribute(XMLNode.attribute(withName: k, stringValue: v) as! XMLNode) }

        func addRaw(_ raw: String?) {
            guard let raw, !raw.isEmpty, let wrapper = try? XMLElement(xmlString: "<h>\(raw)</h>") else { return }
            for child in wrapper.children ?? [] {
                child.detach()
                root.addChild(child)
            }
        }
        addRaw(first?.props["etc.header"])

        let db = XMLElement(name: "DATABASE")
        let dbAttrs: [(String, String)] = first?.props["etc.dbattrs"].map { decodePairs($0) }
            ?? ["version", "level", "size", "language", "country"].map { ($0, "") }
        for (k, v) in dbAttrs {
            db.addAttribute(XMLNode.attribute(withName: k, stringValue: v) as! XMLNode)
        }
        root.addChild(db)
        // künstlich angelegte Kunden (Gerätedaten ohne CUSTOMER) nicht als Element schreiben
        let top = customers.flatMap { $0.props["etc.synthetic"] == "1" ? $0.children : [$0] }
        var maxNo: [String: Int] = [:]
        maxDbno(top, &maxNo)
        appendChildren(top, to: db, maxNo: &maxNo)
        addRaw(first?.props["etc.footer"])

        let doc = XMLDocument(rootElement: root)
        doc.version = "1.0"
        doc.characterEncoding = "UTF-8"
        doc.isStandalone = true
        var text = String(decoding: doc.xmlData(options: [.nodePrettyPrint, .nodeCompactEmptyElement]), as: UTF8.self)
        text = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\n", with: "\r\n")
        var data = Data([0xEF, 0xBB, 0xBF])
        data.append(Data(text.utf8))
        try data.write(to: url, options: .atomic)
    }

    /// dbno: vorhandene Nummern bleiben erhalten, neue Objekte bekommen
    /// je Elementtyp die nächste freie Nummer (fortlaufend über die ganze Datei).
    /// DATABASE-Element für die Übertragung (ohne Messwerte, wie ETC es zum Gerät sendet)
    static func databaseElement(customers: [Node], attrs: [(String, String)], includeRecords: Bool) -> XMLElement {
        let db = XMLElement(name: "DATABASE")
        for (k, v) in attrs { db.addAttribute(XMLNode.attribute(withName: k, stringValue: v) as! XMLNode) }
        let top = customers.flatMap { $0.props["etc.synthetic"] == "1" ? $0.children : [$0] }
        var maxNo: [String: Int] = [:]
        maxDbno(top, &maxNo)
        appendChildren(top, to: db, maxNo: &maxNo, includeRecords: includeRecords)
        return db
    }

    static func appendChildren(_ nodes: [Node], to parent: XMLElement, maxNo: inout [String: Int], includeRecords: Bool = true) {
        for n in nodes {
            let tag = tag(for: n)
            let no: Int
            if let existing = Int(n.props["etc.dbno"] ?? "") {
                no = existing
            } else {
                no = (maxNo[tag] ?? 0) + 1
                maxNo[tag] = no
            }
            let e = element(for: n, tag: tag, dbno: no)
            if includeRecords { for r in n.records { e.addChild(r.xml) } }
            parent.addChild(e)
            appendChildren(n.children, to: e, maxNo: &maxNo, includeRecords: includeRecords)
        }
    }

    static func maxDbno(_ nodes: [Node], _ acc: inout [String: Int]) {
        for n in nodes {
            if let d = Int(n.props["etc.dbno"] ?? "") { acc[tag(for: n)] = max(acc[tag(for: n)] ?? 0, d) }
            maxDbno(n.children, &acc)
        }
    }

    static func element(for n: Node, tag: String, dbno: Int) -> XMLElement {
        var attrs: [String: String] = [:]
        for (k, v) in n.props where k.hasPrefix("etc.") {
            let name = String(k.dropFirst(4))
            if ["tag", "order", "root", "rootattrs", "header", "dbattrs", "footer", "synthetic"].contains(name) { continue }
            attrs[name] = v
        }
        let original = (n.props["etc.order"] ?? "").split(separator: ",").map(String.init)
        // dbno nur schreiben, wenn das Format sie verwendet (neue Objekte: ja)
        if original.isEmpty || original.contains("dbno") { attrs["dbno"] = "\(dbno)" }
        if (attrs["id"] ?? "").isEmpty {
            let ident = Int(n.props["ident"] ?? "") ?? dbno
            attrs["id"] = (idPrefix[tag] ?? "X") + String(format: "%07d", ident)
        }
        attrs["txt"] = n.name
        for m in maps(for: n.kind) {
            var name = m.attr
            if attrs[name] == nil, let alt = alternates[name], attrs[alt] != nil { name = alt }
            let ours = toFile(n.props[m.key] ?? "", m)
            let theirs = attrs[name] ?? ""
            // nur überschreiben, wenn der Wert in der App wirklich geändert wurde
            if fromFile(theirs, m) != (n.props[m.key] ?? "") { attrs[name] = ours }
        }
        if n.kind == .kunde {
            let combined = "\(attrs["firstname"] ?? "") \(attrs["lastname"] ?? "")".trimmingCharacters(in: .whitespaces)
            let ap = n.props["ansprechpartner"] ?? ""
            if ap != combined { attrs["firstname"] = ""; attrs["lastname"] = ap }
        }

        var order = ["dbno", "id", "txt"] + original.filter { !["dbno", "id", "txt"].contains($0) }
        order += attrs.keys.filter { !order.contains($0) }.sorted()

        let e = XMLElement(name: tag)
        for k in order {
            if let v = attrs[k] { e.addAttribute(XMLNode.attribute(withName: k, stringValue: v) as! XMLNode) }
        }
        return e
    }

    // MARK: Hilfen

    static func encodePairs(_ p: [(String, String)]) -> String {
        (try? String(decoding: JSONEncoder().encode(p.map { [$0.0, $0.1] }), as: UTF8.self)) ?? ""
    }

    static func decodePairs(_ s: String) -> [(String, String)] {
        guard let d = s.data(using: .utf8), let a = try? JSONDecoder().decode([[String]].self, from: d) else { return [] }
        return a.compactMap { $0.count == 2 ? ($0[0], $0[1]) : nil }
    }

    /// "2019-05-18" → "18.05.2019"
    static func germanDate(_ iso: String) -> String {
        let p = iso.split(separator: "-")
        return p.count == 3 ? "\(p[2]).\(p[1]).\(p[0])" : iso
    }

    static func err(_ text: String) -> NSError {
        NSError(domain: "ETC", code: 1, userInfo: [NSLocalizedDescriptionKey: text])
    }

    /// Deutsche Bezeichnungen für Attribute von Objekten ohne eigene Maske
    static let labels: [String: String] = [
        "adress": "Straße", "postcode": "PLZ", "location": "Ort / Standort", "country": "Land",
        "notice": "Bemerkung", "type": "Typ", "manufacturer": "Hersteller", "serialno": "Seriennummer",
        "yearofconstruction": "Baujahr", "protectionclass": "Schutzklasse", "nominalvoltage": "Nennspannung",
        "nominalcurrent": "Nennstrom", "nominalpower": "Nennleistung", "powerfactor": "Leistungsfaktor",
        "costunit": "Kostenstelle", "area": "Fläche", "length": "Länge", "width": "Breite", "height": "Höhe",
        "typeofconduction": "Leiterart", "numberofconduction": "Leiteranzahl", "crosssection": "Leiterquerschnitt",
        "characteristic": "Charakteristik", "mainsconnection": "Netzanschluss", "accesories": "Zubehör",
        "touchableparts": "Berührbare Teile", "appliedparts": "Anwendungsteile", "sign": "Prüfzeichen",
        "def01": "Frei 1", "def02": "Frei 2", "def03": "Frei 3", "def04": "Frei 4", "def05": "Frei 5", "def06": "Frei 6",
    ]

    static let tagTitles: [String: String] = [
        "MACHINE": "Maschine", "GROUNDING": "Erdung", "INSTALLATION": "Anlage", "DEVICE": "Gerät",
        "PROPERTY": "Liegenschaft", "PLANE": "Ebene", "ROOM": "Raum", "DEFINABLE": "Frei definierbar",
        "AREA": "Bereich", "LOCATION": "Standort", "ELECTRICALPOTENTIAL": "Potenzial",
        "MEASURINGPOINT": "Messpunkt", "ESD": "ESD",
    ]
}
