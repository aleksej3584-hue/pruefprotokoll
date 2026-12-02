import Foundation

// MARK: - Strukturtypen

enum NodeKind: String, Codable, CaseIterable, Identifiable {
    case kunde, gebaeude, verteiler, rcd, stromkreis, betriebsmittel, objekt

    var id: String { rawValue }

    var title: String {
        switch self {
        case .kunde: return "Kunde"
        case .gebaeude: return "Gebäude"
        case .verteiler: return "Verteiler"
        case .rcd: return "RCD (FI)"
        case .stromkreis: return "Stromkreis"
        case .betriebsmittel: return "Betriebsmittel"
        case .objekt: return "Objekt"
        }
    }

    var icon: String {
        switch self {
        case .kunde: return "person.crop.square"
        case .gebaeude: return "building.2"
        case .verteiler: return "square.grid.3x3"
        case .rcd: return "bolt.shield"
        case .stromkreis: return "bolt"
        case .betriebsmittel: return "powerplug"
        case .objekt: return "cube"
        }
    }

    var childKinds: [NodeKind] {
        switch self {
        case .kunde: return [.gebaeude, .verteiler]
        case .gebaeude: return [.verteiler]
        case .verteiler: return [.rcd, .stromkreis]
        case .rcd: return [.stromkreis]
        case .stromkreis: return [.betriebsmittel]
        case .betriebsmittel, .objekt: return []
        }
    }

    var namePrefix: String {
        switch self {
        case .kunde: return "Kunde"
        case .gebaeude: return "Gebäude"
        case .verteiler: return "Verteiler"
        case .rcd: return "RCD"
        case .stromkreis: return "Stromkreis"
        case .betriebsmittel: return "Betriebsmittel"
        case .objekt: return "Objekt"
        }
    }

    // Auswahllisten wie beim PROFITEST
    static let leiterarten = ["NYM-J", "NYM(N)", "NYIF-J", "NYY", "2XFGY", "H07V-K", "H07V-U", "H05SJ-K", "H07RN-F", "UNBEK."]
    static let querschnitte = ["1,5", "2,5", "4,0", "6,0", "10", "16", "25", "35", "50", "70"]
    static let aderanzahl = ["1", "2", "3", "4", "5", "6", "7", "8", "10"]
    static let stkrCharakteristik = ["B/L", "C/G", "D", "K", "E", "A", "H", "1.6", "3.5", "13",
                                     "gL/gG <5s", "gL/gG <0.4s", "gL/gG <0.2s", "gL/gG <1s"]
    static let stkrNennstrom = ["2,0", "3,0", "4,0", "6,0", "8,0", "10", "13", "16", "20", "25", "32", "35",
                                "40", "50", "63", "80", "100", "125", "160"]
    static let betriebsmittelTypen = ["Steckdose", "Wechselschalter", "Ausschalter", "Serienschalter", "Auslass",
                                      "Leuchte", "Taster", "Dimmer", "Notschalter", "Nottaster", "Rolladenschalter",
                                      "Rolladentaster", "Schluesselschalter", "Schluesseltaster", "Zeitschalter",
                                      "Bewegungsmelder", "Geraetesteckdose", "Telefonanschluss", "TV-Steckdose",
                                      "EDV-Steckdose", "Sprechstelle", "Klingel", "EIB-Aktor", "EIB-Sensor",
                                      "Wasserkocher", "Verteiler", "Ladesäule"]
    /// typische Mängel und Hinweise (wie die Barcode-Listen am PROFITEST)
    static let maengel = ["Abdeckung schadhaft", "Abdeckung fehlt", "Betriebsmittel nicht ordnungsgemäß eingebaut",
                          "Betriebsmittelbezeichnung fehlt", "Gehäuse defekt", "Anlage verschmutzt / Lüftung behindert",
                          "Betriebsmittel falsch", "Zugänglichkeit nicht gewährleistet", "Mechanischer Schutz fehlt",
                          "Verbindung unsachgemäß", "Wärmeschaden", "Brandschutz fehlt",
                          "Material für Umgebungstemperatur nicht geeignet", "Brandschottung fehlt",
                          "Überstromschutz falsch eingestellt", "Dokumentation unvollständig",
                          "Dokumentation nicht aktualisiert", "N-Leiter fehlt", "Plombierung fehlt",
                          "Messbedingungen waren nicht vorteilhaft", "Messwert hat sich verschlechtert",
                          "Prüfobjekt war nicht auffindbar", "Stolpergefahr"]
    static let standorte = ["Wohnzimmer", "Küche", "Bad", "Büro", "Flur", "Gästezimmer", "Garage", "Speicher",
                            "Kinderzimmer", "Werkstatt", "Outdoor"]

    var fields: [FieldDef] {
        let ok = ["i.O.", "n.i.O."]
        switch self {
        case .kunde:
            return [
                FieldDef(key: "adresse", label: "Straße"),
                FieldDef(key: "plz", label: "PLZ"),
                FieldDef(key: "ort", label: "Ort"),
                FieldDef(key: "telefon", label: "Telefon"),
                FieldDef(key: "mail", label: "E-Mail"),
                FieldDef(key: "ansprechpartner", label: "Ansprechpartner"),
                FieldDef(key: "auftrag", label: "Auftrags-Nr."),
                FieldDef(key: "pruefgrund", label: "Prüfgrund",
                         options: ["Neuanlage", "Erweiterung", "Änderung", "Instandsetzung", "Wiederholung / E-Check",
                                   "DIN VDE 0105-100", "DIN VDE 0100-600", "DIN VDE 0829 / EN 50090", "DGUV Vorschrift 3", "Sonstiges"]),
                FieldDef(key: "anlage", label: "Anlage"),
                FieldDef(key: "zaehlernr", label: "Zählernummer"),
                FieldDef(key: "zaehlerstand", label: "Zählerstand", unit: "kWh"),
                FieldDef(key: "evu", label: "VNB (EVU)"),
                FieldDef(key: "netz", label: "Netzform", options: Catalog.netzformen),
                FieldDef(key: "spannung", label: "Nennspannung", unit: "V", options: Catalog.spannungen),
                FieldDef(key: "frequenz", label: "Netzfrequenz", unit: "Hz", options: ["50", "60"]),
                FieldDef(key: "norm", label: "Durchgeführt nach",
                         options: ["DIN VDE 0105", "DIN VDE 0100 Teil 600",
                                   "UVV Elektrische Anlagen und Betriebsmittel DGUV Vorschrift 3", "Sonstige"]),
                FieldDef(key: "pruefer", label: "Prüfer", options: SelectionLists.values(24)),
                FieldDef(key: "datum", label: "Prüfdatum"),
                FieldDef(key: "messgeraet", label: "Messgerät (Typ / Serien-Nr.)"),
                FieldDef(key: "kalibrierung", label: "Messgerät kalibriert bis"),
                FieldDef(key: "protokollnr", label: "Protokoll-Nr."),
                FieldDef(key: "beginn", label: "Prüfung Beginn"),
                FieldDef(key: "ende", label: "Prüfung Ende"),
                FieldDef(key: "naechste", label: "Nächste Prüfung"),
                FieldDef(key: "zyklus", label: "Prüfzyklus", unit: "Monate", options: ["6", "12", "24", "48"]),
                FieldDef(key: "instandsetzung", label: "Mängel instandsetzen bis"),
                FieldDef(key: "protokollort", label: "Ort (Unterschrift)"),
                FieldDef(key: "bemerkung", label: "Bemerkung", options: NodeKind.maengel),
                FieldDef(key: "protokollvorlage", label: "Protokollvorlage",
                         options: ProtocolVariant.allCases.map { $0.rawValue }),
            ]
        case .gebaeude:
            return [
                FieldDef(key: "adresse", label: "Straße"),
                FieldDef(key: "plz", label: "PLZ"),
                FieldDef(key: "ort", label: "Ort"),
                FieldDef(key: "spannung", label: "Netzspannung", unit: "V", options: ["230", "400"]),
                FieldDef(key: "bemerkung", label: "Bemerkung"),
            ]
        case .verteiler:
            return [
                FieldDef(key: "ort", label: "Einbauort", options: SelectionLists.values(64).isEmpty ? NodeKind.standorte : SelectionLists.values(64)),
                FieldDef(key: "bemerkung", label: "Bemerkung", options: NodeKind.maengel),
            ]
        case .rcd:
            return [
                FieldDef(key: "typ", label: "Typ", options: Catalog.rcdTyp),
                FieldDef(key: "art", label: "Charakteristik",
                         options: Catalog.rcdArt),
                FieldDef(key: "idn", label: "Nennfehlerstrom IΔN", unit: "mA", options: Catalog.rcdIdn),
                FieldDef(key: "inenn", label: "Nennstrom", unit: "A",
                         options: Catalog.rcdIn),
                FieldDef(key: "pole", label: "Polzahl", options: ["2", "4"]),
                FieldDef(key: "ia", label: "Auslösestrom IΔ", unit: "mA", measurement: true),
                FieldDef(key: "ta", label: "Auslösezeit tA", unit: "ms", measurement: true),
                FieldDef(key: "ul", label: "Berührungsspannung UΔN", unit: "V", measurement: true),
                FieldDef(key: "taste", label: "Prüftaste", options: ok, measurement: true),
            ]
        case .stromkreis:
            return [
                FieldDef(key: "nr", label: "Nr."),
                FieldDef(key: "leitung", label: "Leiterart", options: Catalog.leitungsarten),
                FieldDef(key: "adern", label: "Leiteranzahl", options: Catalog.adern),
                FieldDef(key: "querschnitt", label: "Leiterquerschnitt", unit: "mm²", options: Catalog.querschnitte),
                FieldDef(key: "pe", label: "PE-Querschnitt (nur falls kleiner)", unit: "mm²", options: Catalog.querschnitte),
                FieldDef(key: "char", label: "Charakteristik", options: Catalog.charakteristik),
                FieldDef(key: "inenn", label: "Nennstrom", unit: "A", options: Catalog.nennstrom),
                FieldDef(key: "bemerkung", label: "Bemerkung", options: NodeKind.maengel),
                FieldDef(key: "rlo", label: "Schutzleiterwiderstand RLO", unit: "Ω", measurement: true),
                FieldDef(key: "riso", label: "Isolationswiderstand RISO", unit: "MΩ", measurement: true),
                FieldDef(key: "zs", label: "Schleifenimpedanz Zs", unit: "Ω", measurement: true),
                FieldDef(key: "ik", label: "Kurzschlussstrom Ik (L-PE)", unit: "A", measurement: true),
                FieldDef(key: "zln", label: "Netzinnenimpedanz ZL-N", unit: "Ω", measurement: true),
                FieldDef(key: "ikln", label: "Kurzschlussstrom Ik (L-N)", unit: "A", measurement: true),
                FieldDef(key: "re", label: "Erdungswiderstand RE", unit: "Ω", measurement: true),
                FieldDef(key: "uln", label: "Spannung U L-N", unit: "V", measurement: true),
                FieldDef(key: "drehfeld", label: "Drehfeld", options: ["rechts", "links", "entfällt"], measurement: true),
                FieldDef(key: "sicht", label: "Besichtigung", options: ok, measurement: true),
                FieldDef(key: "erprobung", label: "Erprobung", options: ok, measurement: true),
            ]
        case .betriebsmittel:
            return [
                FieldDef(key: "typ", label: "Art/Typ", options: Catalog.betriebsmittel),
                FieldDef(key: "ort", label: "Standort", options: SelectionLists.values(64).isEmpty ? NodeKind.standorte : SelectionLists.values(64)),
                FieldDef(key: "leitung", label: "Leiterart", options: Catalog.leitungsarten),
                FieldDef(key: "adern", label: "Leiteranzahl", options: Catalog.adern),
                FieldDef(key: "querschnitt", label: "Leiterquerschnitt", unit: "mm²", options: Catalog.querschnitte),
            ]
        case .objekt:
            return []
        }
    }

    var defaults: [String: String] {
        switch self {
        case .kunde:
            let f = DateFormatter(); f.dateFormat = "dd.MM.yyyy"
            return ["datum": f.string(from: Date()), "spannung": "230", "frequenz": "50", "netz": "TN-C-S",
                    "norm": "DIN VDE 0100 Teil 600"]
        case .gebaeude:
            return ["spannung": "230"]
        case .rcd:
            return ["typ": "A", "art": "RCD", "idn": "30", "inenn": "40", "pole": "4"]
        case .stromkreis:
            return ["leitung": "NYM-J", "adern": "3", "querschnitt": "1,5", "char": "B/L", "inenn": "16"]
        case .betriebsmittel:
            return ["typ": "Steckdose", "leitung": "NYM-J", "adern": "3", "querschnitt": "1,5"]
        default:
            return [:]
        }
    }

    var measurementKeys: [String] { fields.filter { $0.measurement }.map { $0.key } }
}

struct FieldDef: Identifiable {
    let key: String
    let label: String
    var unit: String = ""
    var options: [String] = []
    var measurement = false
    var id: String { key }
}

struct Node: Identifiable, Codable, Hashable {
    var id = UUID()
    var kind: NodeKind
    var name: String
    var props: [String: String] = [:]
    var children: [Node] = []
    /// Messungen und Meldungen aus dem Prüfgerät (MEASUREMENT / REPORT), unverändert aufbewahrt
    var records: [RawElement] = []

    init(id: UUID = UUID(), kind: NodeKind, name: String, props: [String: String] = [:],
         children: [Node] = [], records: [RawElement] = []) {
        self.id = id; self.kind = kind; self.name = name; self.props = props
        self.children = children; self.records = records
    }

    enum CodingKeys: String, CodingKey { case id, kind, name, props, children, records }

    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        kind = try c.decode(NodeKind.self, forKey: .kind)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        props = try c.decodeIfPresent([String: String].self, forKey: .props) ?? [:]
        children = try c.decodeIfPresent([Node].self, forKey: .children) ?? []
        records = try c.decodeIfPresent([RawElement].self, forKey: .records) ?? []
    }

    /// Für die Baumansicht: nil = kein Aufklapp-Pfeil
    var outlineChildren: [Node]? { children.isEmpty ? nil : children }

    /// Verteiler oder – wie im PROFITEST möglich – eine Zuleitung, unter der FI und Stromkreise hängen
    var isContainer: Bool {
        kind == .verteiler || (kind == .stromkreis && children.contains { $0.kind == .rcd || $0.kind == .stromkreis })
    }

    func reIdentified(clearMeasurements: Bool) -> Node {
        var n = self
        n.id = UUID()
        if clearMeasurements {
            for k in kind.measurementKeys { n.props[k] = nil }
            n.records = []
            for k in n.props.keys where k.hasPrefix("chk.") { n.props[k] = nil }
        }
        n.children = children.map { $0.reIdentified(clearMeasurements: clearMeasurements) }
        return n
    }

    mutating func renumber(_ next: inout Int) {
        props["ident"] = String(format: "%08d", next)
        next += 1
        for i in children.indices { children[i].renumber(&next) }
    }

    /// Alle Knoten unterhalb (inkl. sich selbst)
    var allNodes: [Node] { [self] + children.flatMap { $0.allNodes } }
}

// MARK: - Datenspeicher

@MainActor
final class Store: ObservableObject {
    @Published var roots: [Node] = [] {
        didSet { save() }
    }

    let fileURL: URL

    init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Pruefprotokoll", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = ProcessInfo.processInfo.environment["PRUEF_DATA"].map { URL(fileURLWithPath: $0) }
            ?? dir.appendingPathComponent("daten.json")
        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode([Node].self, from: data) {
            var r = decoded
            // ältere Daten ohne Identnummer nachnummerieren
            if r.flatMap({ $0.allNodes }).contains(where: { $0.props["ident"] == nil }) {
                var next = 1
                for i in r.indices { r[i].renumber(&next) }
            }
            roots = r
            renamePlaceholders()
            renameDeviceImports()
        }
    }

    /// Gerätedaten-Kunden, die früher nach ihrem ersten Eintrag hießen („Zuleitung“), verständlich benennen
    private func renameDeviceImports() {
        var r = roots
        var changed = false
        for i in r.indices where r[i].props["etc.synthetic"] == "1" && !r[i].name.hasPrefix("Gerätedaten") {
            let m = r[i].props["messgeraet"] ?? ""
            let serial = m.range(of: "Serien-Nr. ").map { String(m[$0.upperBound...].prefix { $0 != " " }) } ?? ""
            r[i].name = "Gerätedaten\(serial.isEmpty ? "" : " " + serial)" + ((r[i].props["ende"] ?? r[i].props["datum"]).map { " vom \($0)" } ?? "")
            changed = true
        }
        if changed { roots = r }
    }

    /// Alte Platzhalternamen („Kunde0000008“, „Stromkreis0000012“) einmalig in lesbare Namen umbenennen
    private func renamePlaceholders() {
        let pattern = try! NSRegularExpression(pattern: "^(Kunde|Gebäude|Verteiler|RCD|Stromkreis|Betriebsmittel|Objekt)[0-9]{7}$")
        func isPlaceholder(_ s: String) -> Bool { pattern.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil }
        guard roots.flatMap({ $0.allNodes }).contains(where: { isPlaceholder($0.name) }) else { return }
        try? FileManager.default.copyItem(at: fileURL, to: fileURL.deletingLastPathComponent()
            .appendingPathComponent("daten-vor-umbenennung.json"))
        func fix(_ nodes: inout [Node]) {
            var used = Set(nodes.map(\.name))
            for i in nodes.indices {
                if isPlaceholder(nodes[i].name) {
                    let prefix: String = {
                        switch nodes[i].kind {
                        case .kunde: return "Kunde "
                        case .gebaeude: return "Gebäude "
                        case .verteiler: return "UV "
                        case .rcd: return "FI "
                        case .stromkreis: return "F"
                        case .betriebsmittel: return "Betriebsmittel "
                        case .objekt: return "Objekt "
                        }
                    }()
                    var k = 1
                    if nodes[i].kind == .stromkreis, let nr = Int(nodes[i].props["nr"] ?? "") { k = nr }
                    while used.contains("\(prefix)\(k)") { k += 1 }
                    nodes[i].name = "\(prefix)\(k)"
                    used.insert(nodes[i].name)
                }
                fix(&nodes[i].children)
            }
        }
        var r = roots
        fix(&r)
        roots = r
    }

    private func save() {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(roots) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    // Suche / Änderung

    func node(_ id: UUID) -> Node? { Store.find(id, in: roots) }

    func update(_ id: UUID, _ change: (inout Node) -> Void) {
        var r = roots
        if Store.modify(id, in: &r, change) { roots = r }
    }

    /// Vorfahren (vom Kunden abwärts), ohne den Knoten selbst
    func ancestors(of id: UUID) -> [Node] {
        Store.path(to: id, in: roots).map { Array($0.dropLast()) } ?? []
    }

    /// nächste freie Identnummer (fortlaufend über die ganze Datenbank)
    func nextIdent() -> Int {
        let all = roots.flatMap { $0.allNodes }
        return (all.compactMap { Int($0.props["ident"] ?? "") }.max() ?? 0) + 1
    }

    @discardableResult
    func add(_ kind: NodeKind, to parent: UUID?) -> UUID {
        var n = Node(kind: kind, name: "", props: kind.defaults)
        let ident = nextIdent()
        n.props["ident"] = String(format: "%08d", ident)
        n.name = friendlyName(kind, parent: parent)
        if kind == .kunde {
            let d = UserDefaults.standard
            if let p = d.string(forKey: "an.pruefer"), !p.isEmpty { n.props["pruefer"] = p }
            if let m = d.string(forKey: "an.messgeraet"), !m.isEmpty { n.props["messgeraet"] = m }
            if let o = d.string(forKey: "an.ort"), !o.isEmpty { n.props["protokollort"] = o }
            n.props["protokollnr"] = { let f = DateFormatter(); f.dateFormat = "yyyyMMddHHmmss"; return f.string(from: Date()) }()
        }
        if kind == .stromkreis {
            let verteiler = parent.flatMap { p in ([node(p)].compactMap { $0 } + ancestors(of: p)).last { $0.kind == .verteiler } }
            let total = (verteiler?.allNodes.filter { $0.kind == .stromkreis && !$0.name.lowercased().hasPrefix("zuleitung") }.count ?? 0) + 1
            n.props["nr"] = "\(total)"
            n.name = "F\(total)"
        }
        if let p = parent {
            update(p) { $0.children.append(n) }
        } else {
            roots.append(n)
        }
        // neuer Verteiler beginnt mit seiner Zuleitung
        if kind == .verteiler {
            let z = add(.stromkreis, to: n.id)
            update(z) { $0.name = "Zuleitung"; $0.props["nr"] = "0"; $0.props["adern"] = "5"; $0.props["querschnitt"] = "10"
                $0.props["char"] = "gL/gG <5s"; $0.props["inenn"] = "35" }
        }
        return n.id
    }

    /// Verständliche Namen für neue Einträge (statt „Kunde0000008“)
    func friendlyName(_ kind: NodeKind, parent: UUID?) -> String {
        let siblings = parent.flatMap { node($0)?.children } ?? roots
        func next(_ prefix: String) -> String {
            var i = siblings.filter { $0.kind == kind }.count + 1
            while siblings.contains(where: { $0.name == "\(prefix)\(i)" }) { i += 1 }
            return "\(prefix)\(i)"
        }
        switch kind {
        case .kunde:
            var name = "Neuer Kunde"; var i = 2
            while roots.contains(where: { $0.name == name }) { name = "Neuer Kunde \(i)"; i += 1 }
            return name
        case .gebaeude: return next("Gebäude ")
        case .verteiler: return next("UV ")
        case .rcd: return next("FI ")
        case .stromkreis: return next("F")
        case .betriebsmittel: return next("Steckdose ")
        case .objekt: return next("Objekt ")
        }
    }

    func delete(_ id: UUID) {
        var r = roots
        if Store.remove(id, in: &r) { roots = r }
    }

    /// Kopie anlegen (z. B. für Wiederholungsprüfung), optional ohne Messwerte
    @discardableResult
    func duplicate(_ id: UUID, clearMeasurements: Bool) -> UUID? {
        guard let n = node(id) else { return nil }
        var copy = n.reIdentified(clearMeasurements: clearMeasurements)
        var next = nextIdent()
        copy.renumber(&next)
        copy.name += clearMeasurements ? " (neue Prüfung)" : " (Kopie)"
        if clearMeasurements, copy.kind == .kunde {
            copy.props["datum"] = NodeKind.kunde.defaults["datum"]
        }
        if let parent = ancestors(of: id).last {
            update(parent.id) { $0.children.append(copy) }
        } else {
            roots.append(copy)
        }
        return copy.id
    }

    func exportDatabase(to url: URL) throws {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        try enc.encode(roots).write(to: url, options: .atomic)
    }

    func importDatabase(from url: URL) throws {
        let imported = try JSONDecoder().decode([Node].self, from: Data(contentsOf: url))
        roots.append(contentsOf: imported.map { $0.reIdentified(clearMeasurements: false) })
    }

    func importETC(from url: URL) throws -> (count: Int, device: String) {
        var result = try ETCFormat.read(url)
        // Felder, die nur die App kennt (z. B. PE-Querschnitt), über die ETC-Kennung (id) übernehmen
        var appOnly: [String: [String: String]] = [:]
        for n in roots.flatMap({ $0.allNodes }) {
            guard let id = n.props["etc.id"], !id.isEmpty else { continue }
            let keep = n.props.filter { ["pe", "bemerkung"].contains($0.key) && !$0.value.isEmpty }
            if !keep.isEmpty { appOnly[id] = keep }
        }
        func carry(_ n: inout Node) {
            if let id = n.props["etc.id"], let keep = appOnly[id] { for (k, v) in keep where (n.props[k] ?? "").isEmpty { n.props[k] = v } }
            for i in n.children.indices { carry(&n.children[i]) }
        }
        for i in result.nodes.indices { carry(&result.nodes[i]) }
        var next = nextIdent()
        var added: [Node] = []
        for n in result.nodes {
            var c = n.reIdentified(clearMeasurements: false)
            c.renumber(&next)
            added.append(c)
        }
        roots.append(contentsOf: added)
        return (added.count, result.device)
    }

    // MARK: Gerätedaten in Vorhandenes übernehmen

    /// Kennung, unter der ein Objekt im Gerät steht (aus dem Gerät gelesen oder beim Senden aus der Identnummer gebildet)
    static func deviceKey(_ n: Node) -> String? {
        if let id = n.props["etc.id"], !id.isEmpty { return id }
        guard let ident = Int(n.props["ident"] ?? "") else { return nil }
        return (ETCFormat.idPrefix[ETCFormat.tag(for: n)] ?? "X") + String(format: "%07d", ident)
    }

    struct MergeResult { var customer: String; var newObjects: Int; var measurements: Int; var createdCustomer: Bool }

    /// Gerätedaten übernehmen: vorhandene Kunden/Verteiler/Stromkreise werden aktualisiert (Messungen, Gerätefelder),
    /// nur wirklich Neues wird angelegt. Felder, die nur die App kennt (PE, Bemerkung, Besichtigung …), bleiben.
    func importDevice(from url: URL) throws -> [MergeResult] {
        let result = try ETCFormat.read(url)
        var r = roots
        var next = nextIdent()
        var out: [MergeResult] = []

        func keyIndex(_ nodes: [Node]) -> [String: [Int]] {
            var d: [String: [Int]] = [:]
            func walk(_ n: Node, _ path: [Int]) {
                if let k = Store.deviceKey(n) { d[k] = path }
                for (i, c) in n.children.enumerated() { walk(c, path + [i]) }
            }
            for (i, n) in nodes.enumerated() { walk(n, [i]) }
            return d
        }
        func get(_ nodes: inout [Node], _ path: [Int], _ f: (inout Node) -> Void) {
            if path.count == 1 { f(&nodes[path[0]]) } else { get(&nodes[path[0]].children, Array(path.dropFirst()), f) }
        }
        var added = 0, meas = 0
        func merge(_ e: inout Node, _ inc: Node) {
            // Messungen zusammenführen: neue dazu, vorhandene behalten (auch wenn sie im Gerät nicht mehr stehen)
            func key(_ r: RawElement) -> String { [r.name, r.attr("type") ?? "", r.attr("testdate") ?? "", r.attr("txt") ?? ""].joined(separator: "|") }
            let have = Set(e.records.map(key))
            let fresh = inc.records.filter { !have.contains(key($0)) }
            e.records += fresh
            meas += fresh.filter { $0.name == "MEASUREMENT" }.count
            for (k, v) in inc.props where k.hasPrefix("etc.") && !["etc.synthetic"].contains(k) { e.props[k] = v }
            for m in ETCFormat.maps(for: inc.kind) { if let v = inc.props[m.key], !v.isEmpty { e.props[m.key] = v } }
            if inc.kind == .stromkreis, let nr = inc.props["nr"], !nr.isEmpty { e.props["nr"] = nr }
            e.name = inc.name
            if !fresh.isEmpty { DeviceData.fillFields(&e, overwrite: true) }
            for c in inc.children {
                if let i = e.children.firstIndex(where: { Store.deviceKey($0) == Store.deviceKey(c) && Store.deviceKey(c) != nil })
                    ?? e.children.firstIndex(where: { $0.kind == c.kind && $0.name == c.name }) {
                    merge(&e.children[i], c)
                } else {
                    var n = c.reIdentified(clearMeasurements: false)
                    n.renumber(&next)
                    added += n.allNodes.count
                    meas += n.allNodes.flatMap { $0.records }.filter { $0.name == "MEASUREMENT" }.count
                    e.children.append(n)
                }
            }
        }

        for inc in result.nodes {
            added = 0; meas = 0
            let idx = keyIndex(r)
            var target: Int?
            if inc.props["etc.synthetic"] == "1" {
                // Gerätedaten ohne Kunde: dort einordnen, wo schon eines der Objekte liegt
                for c in inc.children { if let k = Store.deviceKey(c), let p = idx[k] { target = p[0]; break } }
                if target == nil { target = r.firstIndex { $0.props["etc.synthetic"] == "1" && $0.props["messgeraet"] == inc.props["messgeraet"] } }
                if let t = target {
                    for c in inc.children {
                        if let k = Store.deviceKey(c), let p = keyIndex(r)[k], p[0] == t {
                            get(&r, p) { merge(&$0, c) }
                        } else if let i = r[t].children.firstIndex(where: { $0.kind == c.kind && $0.name == c.name }) {
                            merge(&r[t].children[i], c)
                        } else {
                            var n = c.reIdentified(clearMeasurements: false); n.renumber(&next)
                            added += n.allNodes.count
                            meas += n.allNodes.flatMap { $0.records }.filter { $0.name == "MEASUREMENT" }.count
                            r[t].children.append(n)
                        }
                    }
                }
            } else if let k = Store.deviceKey(inc), let p = idx[k], p.count == 1 {
                target = p[0]; merge(&r[p[0]], inc)
            } else if let i = r.firstIndex(where: { $0.kind == .kunde && $0.name == inc.name }) {
                target = i; merge(&r[i], inc)
            }
            if let t = target {
                if let d = DeviceData.latestDate(r[t]) { r[t].props["ende"] = d }
                if r[t].props["messgeraet"]?.isEmpty ?? true { r[t].props["messgeraet"] = inc.props["messgeraet"] }
                out.append(MergeResult(customer: r[t].name, newObjects: added, measurements: meas, createdCustomer: false))
            } else {
                var n = inc.reIdentified(clearMeasurements: false); n.renumber(&next)
                r.append(n)
                out.append(MergeResult(customer: n.name, newObjects: n.allNodes.count,
                                       measurements: n.allNodes.flatMap { $0.records }.filter { $0.name == "MEASUREMENT" }.count,
                                       createdCustomer: true))
            }
        }
        roots = r
        return out
    }

    // Rekursive Helfer

    static func find(_ id: UUID, in nodes: [Node]) -> Node? {
        for n in nodes {
            if n.id == id { return n }
            if let f = find(id, in: n.children) { return f }
        }
        return nil
    }

    static func modify(_ id: UUID, in nodes: inout [Node], _ change: (inout Node) -> Void) -> Bool {
        for i in nodes.indices {
            if nodes[i].id == id { change(&nodes[i]); return true }
            if modify(id, in: &nodes[i].children, change) { return true }
        }
        return false
    }

    static func remove(_ id: UUID, in nodes: inout [Node]) -> Bool {
        if let i = nodes.firstIndex(where: { $0.id == id }) { nodes.remove(at: i); return true }
        for i in nodes.indices {
            if remove(id, in: &nodes[i].children) { return true }
        }
        return false
    }

    static func path(to id: UUID, in nodes: [Node]) -> [Node]? {
        for n in nodes {
            if n.id == id { return [n] }
            if let p = path(to: id, in: n.children) { return [n] + p }
        }
        return nil
    }
}
