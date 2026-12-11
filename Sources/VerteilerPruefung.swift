import SwiftUI
import AppKit
import UniformTypeIdentifiers
import PhotosUI
import ImageIO

// MARK: - Inhalt des Protokolls „Verteiler Prüfung“ (Sichtprüfung und Erproben am Verteiler)

enum VP {
    enum Kind: Equatable { case check, temperature, value(String) }   // temperature/value: statt Bemerkung ein Messwert mit Einheit
    struct Item: Identifiable {
        let key: String
        let lines: [String]          // ein- oder zweizeilige Bezeichnung
        var nv = false               // Auswahl „n.v.“ möglich
        var kind: Kind = .check
        var id: String { key }
        var title: String { lines.joined(separator: " ") }
        var unit: String? {
            switch kind { case .check: return nil; case .temperature: return "°C"; case .value(let u): return u }
        }
    }
    struct Section: Identifiable {
        let number: Int
        let title: String
        let items: [Item]
        var id: Int { number }
    }

    static let sections: [Section] = [
        Section(number: 1, title: "Raum und Umfeld", items: [
            Item(key: "zugang", lines: ["Zugänglichkeit"]),
            Item(key: "sauber", lines: ["Sauberkeit des Raumes"]),
            Item(key: "sibel", lines: ["Sicherheitsbeleuchtung"], nv: true),
            Item(key: "lueftung", lines: ["Raumbelüftung"]),
            Item(key: "brand", lines: ["Brandschutz"]),
            Item(key: "pa", lines: ["Potentialausgleich", "z.B. Kabelbahn, Boden"], nv: true),
        ]),
        Section(number: 2, title: "Dokumentation", items: [
            Item(key: "plaene", lines: ["Stromlaufpläne vollständig"]),
            Item(key: "legende", lines: ["Legende"]),
            Item(key: "rcdtest", lines: ["RCD Prüfung halbjährlich", "Test durchgeführt"]),
        ]),
        Section(number: 3, title: "Verteilung", items: [
            Item(key: "bedienertiefe", lines: ["Bedien- und Gangbreite", "(VDE 0100-729, min. 0,7 m)"]),
            Item(key: "beruehrschutz", lines: ["Berührungsschutz"]),
            Item(key: "beschriftung", lines: ["Beschriftungen"]),
            Item(key: "selektiv", lines: ["Selektivität gegeben"]),
            Item(key: "nenngroessen", lines: ["Nenngrößen der Sicherungen", "zum Querschnitte"]),
            Item(key: "trennklemmen", lines: ["Trennklemmen"], nv: true),
            Item(key: "npe", lines: ["Zuordenbarkeit N-, PE-Leiter"]),
            Item(key: "einfuehrung", lines: ["Leitungseinführungen"]),
            Item(key: "zugentlast_v", lines: ["Zugentlastungen"]),
            Item(key: "tempvert", lines: ["Temperaturprüfungen"], kind: .temperature),
            Item(key: "ueberspannung", lines: ["Blitz- Überspannungsschutz"]),
            Item(key: "reserve", lines: ["Platzreserve"]),
            Item(key: "schuetze", lines: ["Abstand von Schützen", "zur Wärmeableitung"]),
        ]),
        Section(number: 4, title: "Kabel und Leitungen", items: [
            Item(key: "querschnitte", lines: ["Querschnitte, Bauart"]),
            Item(key: "verlegung", lines: ["Verlegung, Klemmstellen,", "Dosen"]),
            Item(key: "befestigung", lines: ["Befestigung"]),
            Item(key: "zugentlast_k", lines: ["Zugentlastungen"]),
            Item(key: "funktionserhalt", lines: ["Funktionserhalt"]),
            Item(key: "tempkabel", lines: ["Temperatur", "z.B. bei Kabelhäufungen"], kind: .temperature),
        ]),
        Section(number: 5, title: "Sonstige Betriebsmittel / Räume", items: [
            Item(key: "loescher", lines: ["Feuerlöscher"], nv: true),
            Item(key: "brandtueren", lines: ["Brandschutztüren (Keile usw.)"], nv: true),
            Item(key: "schalter", lines: ["Schalter, Steckdosen,", "Leuchten"], nv: true),
        ]),
        Section(number: 6, title: "Erproben", items: [
            Item(key: "rcdtaste", lines: ["RCD-Prüftaste betätigt"], nv: true),
            Item(key: "schaltgeraete", lines: ["Schalt- und", "Schutzeinrichtungen"]),
            Item(key: "notaus", lines: ["Not-Aus / Not-Halt"], nv: true),
            Item(key: "verriegelung", lines: ["Verriegelungen"], nv: true),
            Item(key: "meldung", lines: ["Melde- und", "Anzeigeeinrichtungen"], nv: true),
            Item(key: "drehfeld", lines: ["Drehfeld rechts"], nv: true),
        ]),
        Section(number: 7, title: "Messungen am Verteiler", items: [
            Item(key: "u_ln", lines: ["Spannung L-N"], kind: .value("V")),
            Item(key: "u_ll", lines: ["Spannung L-L"], nv: true, kind: .value("V")),
            Item(key: "polaritaet", lines: ["Polarität, Anschluss", "N- und PE-Leiter"]),
            Item(key: "pa_durchg", lines: ["Durchgängigkeit", "Schutzpotentialausgleich"], kind: .value("Ω")),
        ]),
    ]

    // Ablage im Verteiler: props["vp.<feld>"]
    static func key(_ k: String) -> String { "vp." + k }

    /// Vorschlagswerte aus dem Programm, solange im Protokoll nichts eingetragen ist
    static func suggestions(_ v: Node, customer: Node?) -> [String: String] {
        let c = customer?.props ?? [:]
        let zul = v.kind == .stromkreis ? v : v.children.first { $0.kind == .stromkreis && $0.name.lowercased().hasPrefix("zuleitung") }
        let zp = zul?.props ?? [:]
        var leitung = [zp["leitung"] ?? "", [zp["adern"], zp["querschnitt"]].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "x")]
            .filter { !$0.isEmpty }.joined(separator: " ")
        if let q = zp["querschnitt"], !q.isEmpty { leitung += "mm²" }
        if let pe = zp["pe"], !pe.isEmpty { leitung += " / PE \(pe)mm²" }
        let sich = [zp["char"] ?? "", (zp["inenn"] ?? "").isEmpty ? "" : "\(zp["inenn"]!) A"].filter { !$0.isEmpty }.joined(separator: " ")
        let objekt = [customer?.name ?? "", c["adresse"] ?? "", [c["plz"], c["ort"]].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")]
            .filter { !$0.isEmpty }.joined(separator: "\n")
        let uv = [v.name, v.props["ort"] ?? ""].filter { !$0.isEmpty }.joined(separator: " ")
        return [
            "objekt": objekt, "uv": uv, "abs_leitung": leitung, "abs_sicherung": sich,
            "datum": c["datum"] ?? "", "pruefer": c["pruefer"] ?? (UserDefaults.standard.string(forKey: "an.pruefer") ?? ""),
            "zaehler_nr": c["zaehlernr"] ?? "", "zaehler_stand": c["zaehlerstand"] ?? "",
            "erdung": zp["re"].flatMap { r -> String? in
                guard let d = Double(r.replacingOccurrences(of: ",", with: ".")) else { return nil }
                return String(format: "%.0f", d * 1000)
            } ?? "",
            "art": (c["pruefgrund"] ?? "").lowercased().hasPrefix("neu") ? "erst" : "wiederholung",
            "anlass": (c["pruefgrund"] ?? "").lowercased().hasPrefix("neu") ? "Erstprüfung" : "Wiederholungsprüfung",
            "netz": c["netz"] ?? "TN-C-S", "spannung": { let u = c["spannung"] ?? ""; return (u.isEmpty || u == "230") ? "230/400 V" : u + " V" }(),
            "auftraggeber": customer?.name ?? "", "betreiber": customer?.name ?? "",
            "geraet": c["messgeraet"].flatMap { $0.isEmpty ? nil : $0 } ?? (UserDefaults.standard.string(forKey: "an.messgeraet") ?? ""),
            "kalibrierung": c["kalibrierung"] ?? "",
            "frist": "48", "erdung_einheit": "mΩ",
        ]
    }

    static func value(_ v: Node, _ k: String, customer: Node?) -> String {
        if let s = v.props[key(k)] { return s }
        if k == "naechste" { return nextDate(value(v, "datum", customer: customer), months: Int(value(v, "frist", customer: customer)) ?? 48) }
        return suggestions(v, customer: customer)[k] ?? ""
    }

    /// Termin der nächsten Prüfung: Prüfdatum + Frist
    static func nextDate(_ datum: String, months: Int) -> String {
        let f = DateFormatter(); f.dateFormat = "dd.MM.yyyy"; f.locale = Locale(identifier: "de_DE")
        guard let d = f.date(from: datum), let n = Calendar.current.date(byAdding: .month, value: months, to: d) else { return "" }
        let m = DateFormatter(); m.dateFormat = "MM/yyyy"
        return m.string(from: n)
    }

    static let anlaesse = ["Erstprüfung", "Wiederholungsprüfung", "Erweiterung", "Änderung", "Instandsetzung"]
    static let netzformen = ["TN-C", "TN-S", "TN-C-S", "TT", "IT"]
    static let fristen = ["6", "12", "24", "36", "48"]

    /// Mängelliste: alle Prüfpunkte mit n.i.O. und alle Stromkreise mit „Bestanden: Nein“
    struct Defect: Identifiable {
        let id: String        // Schlüssel für Einstufung/Maßnahme (vp.<id>.stufe / .massnahme)
        let title: String
        let detail: String
        let refs: String
        let defaultMeasure: String
    }
    @MainActor static func defects(_ v: Node) -> [Defect] {
        var r: [Defect] = []
        for sec in sections {
            for it in sec.items where v.props[key(it.key)] == "n.i.O." {
                let bem = v.props[key(it.key + ".bem")] ?? ""
                let w = v.props[key(it.key + ".wert")].map { "\($0) \(it.unit ?? "")" } ?? ""
                r.append(Defect(id: it.key, title: "\(sec.number). \(it.title)", detail: [bem, w].filter { !$0.isEmpty }.joined(separator: " "),
                                refs: photoRefs(v, it.key), defaultMeasure: "Mangel beseitigen, Instandsetzung durch Elektrofachkraft"))
            }
        }
        for row in ETCReport.measurementRows(v, .stromkreis) where !row.bold && row.passed == "Nein" {
            let c = row.cells
            var d: [String] = []
            if !c[9].isEmpty { d.append("RISO \(c[9])") }
            if !c[7].isEmpty { d.append("Zs \(c[7])") }
            if !c[15].isEmpty { d.append("RLO \(c[15])") }
            let isoBad = !c[9].isEmpty
            r.append(Defect(id: "sk." + c[1], title: "Stromkreis \(c[1])", detail: d.joined(separator: ", "), refs: "",
                            defaultMeasure: isoBad ? "Isolationsfehler suchen und beheben, Messung wiederholen"
                                                   : "Ursache prüfen und beheben, Messung wiederholen"))
        }
        for n in v.allNodes where n.kind == .rcd && Eval.checks(for: n).contains(where: { $0.status == .fail }) {
            r.append(Defect(id: "rcd." + n.name, title: "RCD \(n.name)", detail: "Auslösewerte nicht eingehalten", refs: "",
                            defaultMeasure: "RCD austauschen, Messung wiederholen"))
        }
        return r
    }
    static func stufe(_ v: Node, _ d: Defect) -> String { v.props[key(d.id + ".stufe")] ?? "M" }
    static func measure(_ v: Node, _ d: Defect) -> String {
        let m = v.props[key(d.id + ".massnahme")] ?? ""
        return m.isEmpty ? d.defaultMeasure : m
    }

    /// RCDs im Verteiler für den Druck (Typ, In, IΔN, IΔ, tA, UB)
    static func rcds(_ v: Node) -> [[String]] {
        v.allNodes.filter { $0.kind == .rcd }.map { n in
            let p = n.props
            func u(_ k: String, _ unit: String) -> String { (p[k] ?? "").isEmpty ? "–" : "\(p[k]!) \(unit)" }
            return [n.name, (p["typ"] ?? "").isEmpty ? "–" : p["typ"]!, u("inenn", "A"), u("idn", "mA"), u("ia", "mA"), u("ta", "ms"), u("ul", "V")]
        }
    }

    static func photos(_ v: Node) -> [Remark] {
        guard let s = v.props[key("bilder")], let d = s.data(using: .utf8),
              let r = try? JSONDecoder().decode([Remark].self, from: d) else { return [] }
        return r
    }

    /// „B1, B3“ für die Fotos, die einem Prüfpunkt zugeordnet sind
    static func photoRefs(_ v: Node, _ item: String) -> String {
        photos(v).enumerated().filter { $0.element.title == item }.map { "B\($0.offset + 1)" }.joined(separator: ", ")
    }

    static func photoCaption(_ r: Remark) -> String {
        let item = sections.flatMap(\.items).first { $0.key == r.title }?.title ?? ""
        return [item, r.text].filter { !$0.isEmpty }.joined(separator: " – ")
    }

    /// Ergebnis: von Hand gesetzt, sonst aus den Prüfpunkten (ein n.i.O. = nicht in Ordnung)
    static func result(_ v: Node) -> String {
        if let r = v.props[key("ergebnis")], !r.isEmpty { return r }
        let any = sections.flatMap(\.items).contains { v.props[key($0.key)] == "n.i.O." }
        return any ? "nio" : "io"
    }
}

// MARK: - Eingabe in der App

struct VerteilerPruefungView: View {
    @EnvironmentObject var store: Store
    let id: UUID
    @AppStorage("vp.layout") private var layout = "modern"

    var body: some View {
        if let v = store.node(id) {
            let customer = (store.ancestors(of: id)).first { $0.kind == .kunde }
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("Protokoll „Verteiler Prüfung“ – alle Angaben, danach die Messungen, am Ende als PDF.")
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                    Spacer()
                    Picker("Layout", selection: $layout) {
                        Text("Modern").tag("modern")
                        Text("Klassisch").tag("klassisch")
                    }
                    .pickerStyle(.segmented).frame(width: 220)
                    Button { exportVerteilerPruefung(v, customer: customer) } label: {
                        Label("Als PDF erstellen", systemImage: "doc.richtext")
                    }
                    .buttonStyle(.borderedProminent)
                }

                Card(title: "Kopfdaten", icon: "doc.text", tint: .brand) {
                    Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                        row("Objekt", "objekt", v, customer, multiline: true)
                        row("UV Nr. / Verteiler Ort", "uv", v, customer)
                        GridRow { Text("Absicherung des Verteilers").font(.system(size: 12, weight: .semibold)).gridCellColumns(2) }
                        row("Ort", "abs_ort", v, customer)
                        row("Leitung", "abs_leitung", v, customer)
                        row("F Nr.", "abs_fnr", v, customer)
                        row("Sicherung", "abs_sicherung", v, customer)
                        row("Prüfung am", "datum", v, customer)
                        row("Prüfer", "pruefer", v, customer)
                        GridRow {
                            label("Prüfung nach")
                            Picker("", selection: bind("art", v, customer)) {
                                Text("DIN VDE 0100-600 Erstprüfung").tag("erst")
                                Text("DIN VDE 0105-100 Wiederholungsprüfung").tag("wiederholung")
                            }
                            .labelsHidden().pickerStyle(.radioGroup)
                        }
                        GridRow {
                            label("Prüfanlass")
                            Picker("", selection: bind("anlass", v, customer)) { ForEach(VP.anlaesse, id: \.self) { Text($0).tag($0) } }
                                .labelsHidden().frame(width: 260)
                        }
                        row("Raum-Temperatur", "raumtemp", v, customer, unit: "°C")
                        row("Zähler Nr.", "zaehler_nr", v, customer)
                        row("Zähler Stand", "zaehler_stand", v, customer)
                    }
                }

                Card(title: "Anlage, Auftrag und Messgeräte", icon: "bolt.horizontal", tint: .brand) {
                    Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                        GridRow {
                            label("Netzform")
                            HStack {
                                Picker("", selection: bind("netz", v, customer)) { ForEach(VP.netzformen, id: \.self) { Text($0).tag($0) } }
                                    .pickerStyle(.segmented).labelsHidden().frame(width: 300)
                                Text("Netzspannung").foregroundStyle(.secondary)
                                TextField("", text: bind("spannung", v, customer)).textFieldStyle(.roundedBorder).frame(width: 110)
                            }
                        }
                        row("Auftraggeber", "auftraggeber", v, customer)
                        row("Betreiber", "betreiber", v, customer)
                        row("Errichter (bei Erstprüfung)", "errichter", v, customer)
                        row("Messgerät (Typ / Serien-Nr.)", "geraet", v, customer)
                        row("Kalibriert bis", "kalibrierung", v, customer)
                        row("Weiteres Messgerät", "geraet2", v, customer)
                        row("Kalibriert bis", "kalibrierung2", v, customer)
                    }
                }

                ForEach(VP.sections) { sec in
                    Card(title: "\(sec.number). \(sec.title)", icon: "checklist", tint: .brand) {
                        VStack(spacing: 0) {
                            ForEach(Array(sec.items.enumerated()), id: \.element.id) { i, it in
                                if i > 0 { Divider().opacity(0.5) }
                                HStack(spacing: 12) {
                                    Text(it.title).font(.system(size: 12)).frame(width: 230, alignment: .leading)
                                    Picker("", selection: Binding(get: { store.node(id)?.props[VP.key(it.key)] ?? "" },
                                                                  set: { x in store.update(id) { $0.props[VP.key(it.key)] = x.isEmpty ? nil : x } })) {
                                        Text("–").tag("")
                                        Text("i.O.").tag("i.O.")
                                        Text("n.i.O.").tag("n.i.O.")
                                        if it.nv { Text("n.v.").tag("n.v.") }
                                    }
                                    .pickerStyle(.segmented).labelsHidden().frame(width: it.nv ? 210 : 160)
                                    if let unit = it.unit {
                                        TextField("Messwert", text: plain(it.key + ".wert")).textFieldStyle(.roundedBorder).frame(width: 90)
                                        Text(unit).foregroundStyle(.secondary)
                                        TextField("Bemerkung", text: plain(it.key + ".bem")).textFieldStyle(.roundedBorder)
                                    } else {
                                        TextField("Bemerkung", text: plain(it.key + ".bem")).textFieldStyle(.roundedBorder)
                                    }
                                }
                                .padding(.vertical, 6)
                            }
                            if sec.number == 3 {
                                Divider().opacity(0.5)
                                HStack(spacing: 12) {
                                    Text("Erdungswiderstand").font(.system(size: 12)).frame(width: 230, alignment: .leading)
                                    TextField("", text: bind("erdung", v, customer)).textFieldStyle(.roundedBorder).frame(width: 100)
                                    Picker("", selection: bind("erdung_einheit", v, customer)) { Text("mΩ").tag("mΩ"); Text("Ω").tag("Ω") }
                                        .pickerStyle(.segmented).labelsHidden().frame(width: 90)
                                    Spacer()
                                }
                                .padding(.vertical, 6)
                                HStack(spacing: 8) {
                                    Text("Strombelastung Zuleitung").font(.system(size: 12)).frame(width: 230, alignment: .leading)
                                    ForEach(["L1", "L2", "L3", "N", "PE"], id: \.self) { l in
                                        Text(l).foregroundStyle(.secondary)
                                        TextField("", text: plain("strom_" + l)).textFieldStyle(.roundedBorder).frame(width: 60)
                                        Text("A").foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                }
                                .padding(.vertical, 6)
                            }
                        }
                    }
                }

                Card(title: "Mängelliste", icon: "exclamationmark.triangle", tint: .orange) {
                    let defs = VP.defects(v)
                    if defs.isEmpty {
                        Text("Keine Mängel: Hier erscheinen automatisch alle Prüfpunkte mit n.i.O. und alle Stromkreise mit „Bestanden: Nein“.")
                            .font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                    ForEach(Array(defs.enumerated()), id: \.element.id) { i, d in
                        if i > 0 { Divider().opacity(0.5) }
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text("\(i + 1).").font(.system(size: 12, weight: .semibold)).frame(width: 24, alignment: .trailing)
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(d.title).font(.system(size: 12, weight: .semibold))
                                    if !d.detail.isEmpty { Text(d.detail).font(.system(size: 11)).foregroundStyle(.secondary) }
                                    if !d.refs.isEmpty { Text("Bild " + d.refs).font(.system(size: 11)).foregroundStyle(Color.brand) }
                                }
                                HStack {
                                    Picker("", selection: Binding(get: { store.node(id).map { VP.stufe($0, d) } ?? "M" },
                                                                  set: { x in store.update(id) { $0.props[VP.key(d.id + ".stufe")] = x } })) {
                                        Text("H").tag("H"); Text("M").tag("M"); Text("W").tag("W")
                                    }
                                    .pickerStyle(.segmented).labelsHidden().frame(width: 120)
                                    .help("H = Hinweis, M = Mangel, W = wesentlicher Mangel")
                                    TextField(d.defaultMeasure, text: plain(d.id + ".massnahme")).textFieldStyle(.roundedBorder)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                Card(title: "Nächste Prüfung", icon: "calendar", tint: .brand) {
                    HStack(spacing: 12) {
                        Text("Empfohlene Frist").font(.system(size: 12)).foregroundStyle(.secondary)
                        Picker("", selection: bind("frist", v, customer)) {
                            ForEach(VP.fristen, id: \.self) { Text("\($0) Monate").tag($0) }
                        }
                        .labelsHidden().frame(width: 140)
                        Text("Nächste Prüfung").font(.system(size: 12)).foregroundStyle(.secondary)
                        TextField("MM/JJJJ", text: bind("naechste", v, customer)).textFieldStyle(.roundedBorder).frame(width: 110)
                        Spacer()
                    }
                    Text("Ortsfeste Anlagen üblich 4 Jahre (DGUV V3), in Küchen/feuchten Räumen und bei Mängeln kürzer.")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                }

                Card(title: "Bemerkungen und Ergebnis", icon: "text.bubble", tint: .brand) {
                    TextField("Bemerkungen", text: plain("bemerkungen"), axis: .vertical)
                        .textFieldStyle(.roundedBorder).lineLimit(3...10)
                    HStack {
                        Text("Ergebnis der geprüften Anlage").font(.system(size: 12))
                        Picker("", selection: Binding(get: { VP.result(store.node(id) ?? v) },
                                                      set: { x in store.update(id) { $0.props[VP.key("ergebnis")] = x } })) {
                            Text("in Ordnung").tag("io")
                            Text("nicht in Ordnung").tag("nio")
                        }
                        .pickerStyle(.segmented).labelsHidden().frame(width: 260)
                        Text("(vorgeschlagen aus den Prüfpunkten)").font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                }

                Card(title: "Bilder", icon: "photo.on.rectangle", tint: .brand) {
                    VPPhotos(id: id)
                }
            }
        }
    }

    private func label(_ s: String) -> some View {
        Text(s).font(.system(size: 12)).foregroundStyle(.secondary).frame(width: 170, alignment: .trailing)
    }

    @ViewBuilder
    private func row(_ title: String, _ k: String, _ v: Node, _ c: Node?, multiline: Bool = false, unit: String = "") -> some View {
        GridRow {
            label(title)
            HStack {
                if multiline {
                    TextField("", text: bind(k, v, c), axis: .vertical).textFieldStyle(.roundedBorder).lineLimit(1...4)
                } else {
                    TextField("", text: bind(k, v, c)).textFieldStyle(.roundedBorder)
                }
                if !unit.isEmpty { Text(unit).foregroundStyle(.secondary) }
            }
        }
    }

    /// Feld mit Vorschlag aus dem Programm (Kunde, Zuleitung …)
    private func bind(_ k: String, _ v: Node, _ c: Node?) -> Binding<String> {
        Binding(get: { store.node(id).map { VP.value($0, k, customer: c) } ?? "" },
                set: { x in store.update(id) { $0.props[VP.key(k)] = x } })
    }

    private func plain(_ k: String) -> Binding<String> {
        Binding(get: { store.node(id)?.props[VP.key(k)] ?? "" },
                set: { x in store.update(id) { $0.props[VP.key(k)] = x.isEmpty ? nil : x } })
    }
}

/// Bilder zum Protokoll (nummeriert, „B= Bild Nr.“), optional einem Prüfpunkt zugeordnet (Remark.title = Schlüssel)
final class VPPhotoState: ObservableObject {
    @Published var picked: [PhotosPickerItem] = []
    @Published var targeted = false
    @Published var busy = 0
}

enum VPPhotoStore {
    /// Foto (auch HEIC vom iPhone) richtig gedreht, verkleinert (max. 2400 px) als JPEG im Bilderordner ablegen
    static func save(_ data: Data) -> String? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                     kCGImageSourceCreateThumbnailWithTransform: true,
                                     kCGImageSourceThumbnailMaxPixelSize: 2400]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary),
              let jpg = NSBitmapImageRep(cgImage: cg).representation(using: .jpeg, properties: [.compressionFactor: 0.82])
        else { return nil }
        let name = UUID().uuidString + ".jpg"
        do { try jpg.write(to: Remarks.imageDir.appendingPathComponent(name)); return name } catch { return nil }
    }

    static func load(_ provider: NSItemProvider, _ done: @escaping (Data?) -> Void) {
        if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            _ = provider.loadObject(ofClass: URL.self) { url, _ in done(url.flatMap { try? Data(contentsOf: $0) }) }
        } else {
            let type = provider.registeredTypeIdentifiers.first { UTType($0)?.conforms(to: .image) == true } ?? UTType.image.identifier
            provider.loadDataRepresentation(forTypeIdentifier: type) { d, _ in done(d) }
        }
    }
}

struct VPPhotos: View {
    @EnvironmentObject var store: Store
    let id: UUID
    @StateObject private var st = VPPhotoState()

    var body: some View {
        let list = photos
        let items = VP.sections.flatMap(\.items)
        let node = store.node(id)
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(list.enumerated()), id: \.element.id) { i, r in
                HStack(alignment: .top, spacing: 12) {
                    Group {
                        if let u = Remarks.imageURL(r), let img = NSImage(contentsOf: u) {
                            Image(nsImage: img).resizable().scaledToFill()
                        } else { Color.secondary.opacity(0.1) }
                    }
                    .frame(width: 130, height: 98).clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(alignment: .topLeading) {
                        Text("B\(i + 1)").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                            .padding(.horizontal, 6).padding(.vertical, 2).background(Color.brand, in: Capsule()).padding(5)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Picker("Gehört zu", selection: Binding(get: { photos.indices.contains(i) ? photos[i].title : "" },
                                                               set: { x in change { if $0.indices.contains(i) { $0[i].title = x } } })) {
                            Text("Verteiler allgemein").tag("")
                            let bad = items.filter { node?.props[VP.key($0.key)] == "n.i.O." }
                            if !bad.isEmpty {
                                Section("Mängel (n.i.O.)") { ForEach(bad) { Text("⚠︎ " + $0.title).tag($0.key) } }
                            }
                            ForEach(VP.sections) { sec in
                                Section("\(sec.number). \(sec.title)") {
                                    ForEach(sec.items.filter { node?.props[VP.key($0.key)] != "n.i.O." }) { Text($0.title).tag($0.key) }
                                }
                            }
                        }
                        .frame(maxWidth: 360)
                        TextField("Beschreibung, z. B. Abdeckung gebrochen", text: Binding(get: { photos.indices.contains(i) ? photos[i].text : "" },
                                                                set: { x in change { if $0.indices.contains(i) { $0[i].text = x } } }))
                            .textFieldStyle(.roundedBorder)
                    }
                    Button(role: .destructive) { change { if $0.indices.contains(i) { $0.remove(at: i) } } } label: { Image(systemName: "trash") }
                        .buttonStyle(.borderless)
                }
            }

            // Ablagefläche: Fotos hierher ziehen (Finder, Fotos-App, AirDrop-Ordner)
            VStack(spacing: 10) {
                Image(systemName: st.busy > 0 ? "hourglass" : "photo.badge.plus").font(.system(size: 26)).foregroundStyle(Color.brand)
                Text(st.busy > 0 ? "Fotos werden übernommen …" : "Fotos hierher ziehen").font(.system(size: 13, weight: .semibold))
                HStack(spacing: 8) {
                    Button { pickFiles() } label: { Label("Aus Dateien …", systemImage: "folder") }
                    PhotosPicker(selection: $st.picked, matching: .images) { Label("Aus Fotos-Mediathek …", systemImage: "photo.on.rectangle") }
                }
                .controlSize(.small)
                Text("Direkt vom iPhone: Menü Ablage › „Von iPhone importieren“ › „Foto aufnehmen“. Das Foto landet hier.")
                    .font(.system(size: 11)).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity).padding(16)
            .background(RoundedRectangle(cornerRadius: 10).fill(st.targeted ? Color.brand.opacity(0.08) : Color.secondary.opacity(0.05)))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(st.targeted ? Color.brand : Color.secondary.opacity(0.3),
                                                                     style: StrokeStyle(lineWidth: 1.2, dash: [5, 4])))
            .onDrop(of: [.image, .fileURL], isTargeted: $st.targeted) { providers in importProviders(providers); return true }
        }
        .importsItemProviders([.image]) { providers in importProviders(providers); return true }
        .onChange(of: st.picked) { _, items in
            guard !items.isEmpty else { return }
            for it in items {
                st.busy += 1
                Task {
                    let d = try? await it.loadTransferable(type: Data.self)
                    await MainActor.run { add(d); st.busy -= 1 }
                }
            }
            st.picked = []
        }
    }

    private func importProviders(_ providers: [NSItemProvider]) {
        for p in providers {
            st.busy += 1
            VPPhotoStore.load(p) { d in DispatchQueue.main.async { add(d); st.busy -= 1 } }
        }
    }

    private func add(_ data: Data?) {
        guard let data, let name = VPPhotoStore.save(data) else { return }
        change { $0.append(Remark(title: "", text: "", image: name)) }
    }

    private func pickFiles() {
        let p = NSOpenPanel(); p.allowedContentTypes = [.image]; p.allowsMultipleSelection = true
        if p.runModal() == .OK { for u in p.urls { add(try? Data(contentsOf: u)) } }
    }

    private var photos: [Remark] {
        guard let s = store.node(id)?.props[VP.key("bilder")], let d = s.data(using: .utf8),
              let r = try? JSONDecoder().decode([Remark].self, from: d) else { return [] }
        return r
    }

    private func change(_ f: (inout [Remark]) -> Void) {
        var r = photos
        f(&r)
        store.update(id) { $0.props[VP.key("bilder")] = Remarks.encode(r) }
    }
}

@MainActor func exportVerteilerPruefung(_ v: Node, customer: Node?) {
    let panel = NSSavePanel()
    panel.allowedContentTypes = [.pdf]
    panel.nameFieldStringValue = "Verteiler Prüfung \(v.name).pdf"
    guard panel.runModal() == .OK, let url = panel.url else { return }
    let modern = (UserDefaults.standard.string(forKey: "vp.layout") ?? "modern") == "modern"
    let ok = modern ? VPModern.writePDF(v, customer: customer, to: url) : VPReport.writePDF(v, customer: customer, to: url)
    if ok { NSWorkspace.shared.open(url) }
    else { showError("PDF konnte nicht erstellt werden.") }
}

// MARK: - PDF im Layout der Vorlage

@MainActor
enum VPReport {
    static let inch: CGFloat = 72
    static let pageW: CGFloat = 8.268 * 72, pageH: CGFloat = 11.693 * 72
    static let left: CGFloat = 0.9847 * 72, right: CGFloat = 0.3937 * 72
    static let top: CGFloat = 168, bottom: CGFloat = 0.6694 * 72
    static var contentW: CGFloat { pageW - left - right }

    static var briefkopf: NSImage? {
        let d = UserDefaults.standard
        if let p = d.string(forKey: "vp.briefkopf"), let i = NSImage(contentsOfFile: p) { return i }
        let u = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Pruefprotokoll/Briefkopf.png")
        return NSImage(contentsOf: u)
    }

    static func font(_ size: CGFloat, bold: Bool = false, light: Bool = false) -> NSFont {
        // wie in der Vorlage Calibri; auf dem Mac ohne Office ersatzweise Seravek (ähnlich schmal und rund)
        let names = light ? ["Calibri Light", "Carlito", "Seravek-Light", "HelveticaNeue-Light"]
                          : (bold ? ["Calibri-Bold", "Carlito-Bold", "Seravek-Bold", "HelveticaNeue-Bold"] : ["Calibri", "Carlito", "Seravek", "HelveticaNeue"])
        for n in names { if let f = NSFont(name: n, size: size) { return f } }
        return bold ? .boldSystemFont(ofSize: size) : .systemFont(ofSize: size)
    }

    static func box(_ checked: Bool) -> String { checked ? "☒" : "☐" }

    // Seitenaufbau als Folge von Zeichenbefehlen
    final class Doc {
        var pages: [[(CGContext) -> Void]] = [[]]
        var y: CGFloat = top
        func newPage() { pages.append([]); y = top }
        func ensure(_ h: CGFloat) { if y + h > pageH - bottom - 20 { newPage() } }
        func add(_ op: @escaping (CGContext) -> Void) { pages[pages.count - 1].append(op) }
    }

    static func text(_ s: String, _ f: NSFont, x: CGFloat, y: CGFloat, w: CGFloat = 400, color: NSColor = .black) -> (CGContext) -> Void {
        { ctx in
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
            let a = NSAttributedString(string: s, attributes: [.font: f, .foregroundColor: color])
            a.draw(with: CGRect(x: x, y: y, width: w, height: 1000), options: [.usesLineFragmentOrigin])
            NSGraphicsContext.restoreGraphicsState()
        }
    }

    static func width(_ s: String, _ f: NSFont) -> CGFloat {
        NSAttributedString(string: s, attributes: [.font: f]).size().width
    }

    static func height(_ s: String, _ f: NSFont, w: CGFloat) -> CGFloat {
        NSAttributedString(string: s, attributes: [.font: f])
            .boundingRect(with: NSSize(width: w, height: 10000), options: [.usesLineFragmentOrigin]).height
    }

    /// Text mit Unterstrich (wie die ausgefüllten Felder der Vorlage)
    static func under(_ s: String, _ f: NSFont, x: CGFloat, y: CGFloat, minW: CGFloat = 0) -> (CGContext) -> Void {
        let w = max(minW, width(s, f) + 4)
        return { ctx in
            text(s, f, x: x + 2, y: y)(ctx)
            ctx.setStrokeColor(NSColor.black.cgColor); ctx.setLineWidth(0.9)
            let ly = y + f.ascender - f.descender + 1
            ctx.move(to: CGPoint(x: x, y: ly)); ctx.addLine(to: CGPoint(x: x + w, y: ly)); ctx.strokePath()
        }
    }

    static func drawImage(_ img: NSImage, in r: CGRect) -> (CGContext) -> Void {
        { ctx in
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
            img.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            NSGraphicsContext.restoreGraphicsState()
        }
    }

    static func fit(_ img: NSImage, _ box: CGRect) -> CGRect {
        let s = min(box.width / img.size.width, box.height / img.size.height)
        let w = img.size.width * s, h = img.size.height * s
        return CGRect(x: box.midX - w / 2, y: box.minY, width: w, height: h)
    }

    /// Aufbau wie das fertige Protokoll: Seite 1 Stammdaten, Seite 2 Abkürzungen + 1./2., Seite 3 3./4.,
    /// Seite 4 5. + Bemerkungen + Ergebnis + Unterschrift, dann Bilder, dann die Messwerte aus dem ETC-Protokoll
    static func writePDF(_ v: Node, customer: Node?, to url: URL) -> Bool {
        let p = v.props
        func val(_ k: String) -> String { VP.value(v, k, customer: customer) }
        func raw(_ k: String) -> String { p[VP.key(k)] ?? "" }
        func dash(_ s: String) -> String { s.isEmpty ? "-" : s }
        let doc = Doc()
        var plain = Set<Int>()          // Seiten nur mit Bild (ohne Kopf und Fuß)
        let f14 = font(14), f14b = font(14, bold: true), f12b = font(12, bold: true), f16b = font(16, bold: true)
        let lh: CGFloat = 17

        // ---------- Seite 1 ----------
        let title = "Verteiler Prüfung", tf = font(48)
        doc.add(text(title, tf, x: (pageW - width(title, tf)) / 2 + 8, y: doc.y - 14, w: 500))
        doc.y += 78
        func labelBlock(_ label: String, _ value: String) {
            doc.add(text(label, f14b, x: left, y: doc.y)); doc.y += lh
            let h = max(lh, height(value, f14, w: contentW))
            doc.add(text(value, f14, x: left, y: doc.y, w: contentW)); doc.y += h + 18
        }
        labelBlock("Objekt:", val("objekt"))
        labelBlock("UV Nr./Verteiler Ort:", val("uv"))
        doc.add(text("Absicherung des Verteilers:", f14b, x: left, y: doc.y)); doc.y += lh
        for (l, k) in [("Ort:", "abs_ort"), ("Leitung:", "abs_leitung"), ("F Nr.", "abs_fnr"), ("Sicherung:", "abs_sicherung")] {
            doc.add(text(l, f14, x: left, y: doc.y))
            doc.add(text(dash(val(k)), f14, x: left + 0.9847 * inch, y: doc.y, w: contentW - inch)); doc.y += lh
        }
        doc.y += 18
        doc.add(text("Prüfung am:  \(val("datum"))", f14b, x: left, y: doc.y))
        doc.add(text("Prüfer: \(val("pruefer"))", f14b, x: left + 3.7409 * inch, y: doc.y, w: 250)); doc.y += lh + 17
        doc.add(text("Prüfung nach:", f14, x: left, y: doc.y)); doc.y += lh + 1
        let art = val("art")
        doc.add(text("\(box(art == "erst")) DIN VDE 0100-600 Erstprüfung", f14, x: left, y: doc.y)); doc.y += lh + 1
        doc.add(text("\(box(art != "erst")) DIN VDE 0105-100 Wiederholungsprüfung", f14, x: left, y: doc.y)); doc.y += lh * 3
        let rt = raw("raumtemp")
        let rtl = "Raum-Temperatur: "
        doc.add(text(rtl, f14, x: left, y: doc.y))
        doc.add(under(rt.isEmpty ? "" : rt + "°C", f14, x: left + width(rtl, f14), y: doc.y, minW: 30)); doc.y += lh + 2
        let zl = "Zähler Nr. ", zs = "Zähler Stand "
        doc.add(text(zl, f14, x: left, y: doc.y))
        let zx = left + width(zl, f14)
        doc.add(under(dash(val("zaehler_nr")), font(11), x: zx, y: doc.y + 3, minW: 78))
        doc.add(text(zs, f14, x: zx + 84, y: doc.y))
        doc.add(under(dash(val("zaehler_stand")), font(11), x: zx + 84 + width(zs, f14), y: doc.y + 3, minW: 78))
        doc.y += lh + 16

        // Angaben nach DIN VDE 0100-600 / 0105-100: Anlass, Netz, Auftrag, Messgeräte
        let g12 = font(12), f12l = font(12), lw: CGFloat = 1.8 * inch
        func info(_ l: String, _ s: String) {
            guard !s.isEmpty else { return }
            doc.add(text(l, f12l, x: left, y: doc.y))
            let h = max(15, height(s, g12, w: contentW - lw))
            doc.add(text(s, g12, x: left + lw, y: doc.y, w: contentW - lw)); doc.y += h + 1
        }
        info("Prüfanlass:", val("anlass"))
        info("Netzform / Spannung:", [val("netz"), val("spannung")].filter { !$0.isEmpty }.joined(separator: "   "))
        info("Auftraggeber:", val("auftraggeber"))
        if val("betreiber") != val("auftraggeber") { info("Betreiber:", val("betreiber")) }
        if val("anlass") == "Erstprüfung" || !raw("errichter").isEmpty { info("Errichter:", val("errichter")) }
        func geraet(_ g: String, _ k: String) -> String { g.isEmpty ? "" : g + (k.isEmpty ? "" : "  (kalibriert bis \(k))") }
        info("Messgerät:", geraet(val("geraet"), val("kalibrierung")))
        info("Messgerät 2:", geraet(raw("geraet2"), raw("kalibrierung2")))

        // ---------- Seite 2 ff.: Prüfpunkte ----------
        doc.newPage()
        doc.add(text("Abkürzungen:", f14, x: left, y: doc.y)); doc.y += lh + 8
        doc.add(text("i.O.= in Ordnung", f12b, x: left, y: doc.y))
        doc.add(text("n.i.O.= nicht in Ordnung", f12b, x: left + 1.55 * inch, y: doc.y))
        doc.add(text("n.v.= nicht vorhanden", f12b, x: left + 3.6 * inch, y: doc.y)); doc.y += lh + 3
        doc.add(text("H= Hinweis", f12b, x: left, y: doc.y))
        doc.add(text("M= Mangel", f12b, x: left + 1.1 * inch, y: doc.y))
        doc.add(text("W= wesentlicher Mangel", f12b, x: left + 2.3 * inch, y: doc.y))
        doc.add(text("B= Bild Nr.", f12b, x: left + 4.6 * inch, y: doc.y)); doc.y += lh + 30

        let bulletX = left + 0.33 * inch, ind = left + 0.5 * inch, tabBox = left + 2.44 * inch, tabBem = left + 4.37 * inch
        for sec in VP.sections {
            if sec.number == 3 || sec.number == 5 { doc.newPage() }   // Seitenumbrüche wie in der Vorlage
            let roomy = sec.number <= 2 || sec.number == 5
            let step: CGFloat = roomy ? 27 : 18
            doc.ensure(step * 3)
            doc.add(text("\(sec.number). \(sec.title)", f14b, x: left, y: doc.y)); doc.y += roomy ? 28 : 19
            func bullet(_ label: String) {
                doc.add(text("▪", font(10), x: bulletX, y: doc.y + 3))
                doc.add(text(label, f14, x: ind, y: doc.y, w: 600))
            }
            for it in sec.items {
                let state = raw(it.key)
                doc.ensure(step * CGFloat(it.lines.count))
                for (li, line) in it.lines.enumerated() {
                    if li == 0 { bullet(line) } else { doc.add(text(line, f14, x: ind, y: doc.y, w: 600)) }
                    if li == it.lines.count - 1 {
                        var boxes = "\(box(state == "i.O."))i.O. \(box(state == "n.i.O."))n.i.O."
                        if it.nv { boxes += " \(box(state == "n.v."))n.v." }
                        let bx = max(tabBox, ind + width(line, f14) + 8)
                        doc.add(text(boxes, f14, x: bx, y: doc.y, w: 400))
                        let rx = max(tabBem, bx + width(boxes, f14) + 8), restW = left + contentW - rx
                        if case .value(let unit) = it.kind {
                            let t = raw(it.key + ".wert")
                            doc.add(under(t.isEmpty ? "       \(unit)" : "\(t) \(unit)", f14, x: rx, y: doc.y, minW: 60))
                            let b = [raw(it.key + ".bem"), VP.photoRefs(v, it.key).isEmpty ? "" : "(\(VP.photoRefs(v, it.key)))"]
                                .filter { !$0.isEmpty }.joined(separator: " ")
                            if !b.isEmpty { doc.add(text(b, font(11), x: rx + max(66, width("\(t) \(unit)", f14) + 10), y: doc.y + 2, w: restW - 70)) }
                        } else if it.kind == .temperature {
                            let t = raw(it.key + ".wert")
                            if it.key == "tempkabel" {
                                doc.add(text("Temp.:", f14, x: rx, y: doc.y))
                                doc.add(under(t.isEmpty ? "" : "\(t) °C", f14, x: rx + width("Temp.:", f14), y: doc.y, minW: 40))
                            } else {
                                doc.add(text(t.isEmpty ? "°C" : "\(t) °C", f14, x: rx + 40, y: doc.y))
                            }
                        } else {
                            doc.add(text("Bemerkung:", f14, x: rx, y: doc.y, w: restW))
                            let refs = VP.photoRefs(v, it.key)
                            let b = [raw(it.key + ".bem"), refs.isEmpty ? "" : "(\(refs))"].filter { !$0.isEmpty }.joined(separator: " ")
                            if !b.isEmpty {
                                let bw = width("Bemerkung: ", f14), bf = font(11)
                                doc.add(text(b, bf, x: rx + bw, y: doc.y + 2, w: restW - bw))
                                doc.y += max(0, height(b, bf, w: restW - bw) - lh + 2)
                            }
                        }
                    }
                    doc.y += li < it.lines.count - 1 ? (roomy ? 22 : 16) : step
                }
            }
            if sec.number == 3 {
                bullet("Erdungswiederstand")
                let e = val("erdung")
                let eu = val("erdung_einheit")
                doc.add(under(e.isEmpty ? "     \(eu)" : "\(e)  \(eu)", f14, x: tabBox, y: doc.y, minW: 60)); doc.y += step
                bullet("Strombelastung Zuleitung")
                let sx = max(tabBox, ind + width("Strombelastung Zuleitung", f14) + 10)
                func s(_ l: String, _ x: CGFloat) {
                    let a = raw("strom_" + l), lab = "\(l)  \(a.isEmpty ? "      " : a)"
                    doc.add(under(lab, f14, x: x, y: doc.y))
                    doc.add(text("A", f14, x: x + width(lab, f14) + 8, y: doc.y))
                }
                s("L1", sx); s("L2", sx + 1.05 * inch); s("L3", sx + 2.1 * inch); doc.y += lh + 3
                s("N", sx); s("PE", sx + 1.05 * inch); doc.y += lh
            }
            doc.y += roomy ? 22 : 50
        }

        // RCD-Werte (Typ, In, IΔN, IΔ, tA, UB)
        let rc = VP.rcds(v)
        if !rc.isEmpty {
            let hdr = ["RCD", "Typ", "In", "IΔN", "IΔ", "tA", "UB"]
            let cw: [CGFloat] = [1.3, 0.6, 0.8, 0.8, 0.9, 0.8, 0.8].map { $0 * inch }
            doc.ensure(lh * 3)
            doc.add(text("RCD-Prüfung (Auslösewerte)", f14b, x: ind, y: doc.y)); doc.y += lh + 4
            func line(_ cells: [String], _ f: NSFont) {
                var x = ind
                for (i, c) in cells.enumerated() { doc.add(text(c, f, x: x, y: doc.y, w: cw[i])); x += cw[i] }
                doc.y += 16
            }
            line(hdr, font(11, bold: true))
            for r in rc { doc.ensure(16); line(r, font(11)) }
            doc.y += 14
        }

        // Mängelliste
        let defs = VP.defects(v)
        if !defs.isEmpty {
            doc.ensure(lh * 4)
            doc.add(text("Mängelliste:", f14b, x: ind, y: doc.y)); doc.y += lh + 6
            let mw = left + contentW - ind
            for (i, dd) in defs.enumerated() {
                let head = "\(i + 1).  [\(VP.stufe(v, dd))]  \(dd.title)" + (dd.detail.isEmpty ? "" : " – \(dd.detail)") + (dd.refs.isEmpty ? "" : "  (\(dd.refs))")
                let meas = "Maßnahme: " + VP.measure(v, dd)
                let h = height(head, font(12), w: mw) + height(meas, font(11), w: mw - 24) + 8
                doc.ensure(h)
                doc.add(text(head, font(12), x: ind, y: doc.y, w: mw)); doc.y += height(head, font(12), w: mw)
                doc.add(text(meas, font(11), x: ind + 24, y: doc.y, w: mw - 24)); doc.y += height(meas, font(11), w: mw - 24) + 8
            }
            doc.y += 10
        }

        // Nächste Prüfung
        doc.ensure(lh * 2)
        doc.add(text("Empfohlene Frist bis zur nächsten Prüfung:  \(val("frist")) Monate", f14, x: ind, y: doc.y)); doc.y += lh + 2
        doc.add(text("Nächste Prüfung:  \(val("naechste"))", f14b, x: ind, y: doc.y)); doc.y += lh

        // Bemerkungen
        doc.y += 20
        let bem = raw("bemerkungen")
        let bh = height(bem, f14, w: left + contentW - ind)
        doc.ensure(bh + lh + 20)
        doc.add(text("Bemerkungen:", f14b, x: ind, y: doc.y)); doc.y += lh + 9
        doc.add(text(bem, f14, x: ind, y: doc.y, w: left + contentW - ind)); doc.y += max(lh, bh)

        // Ergebnis (mit Unterschriftszeile unten auf derselben Seite)
        if doc.y + 40 + 90 > pageH - bottom - 20 - 50 - 20 { doc.newPage() }
        doc.y = max(doc.y + 40, doc.pages.count == 4 ? 520 : doc.y + 40)
        let res = VP.result(v)
        doc.add(text("Ergebnis der geprüften Anlage:", f16b, x: left, y: doc.y)); doc.y += 26
        doc.add(text(box(res == "io"), font(18), x: left, y: doc.y - 1))
        doc.add(text("in Ordnung", f16b, x: left + 24, y: doc.y)); doc.y += 28
        doc.add(text(box(res == "nio"), font(18), x: left, y: doc.y - 1))
        doc.add(text("nicht in Ordnung", f16b, x: left + 24, y: doc.y))

        // Unterschriftszeile unten: Prüfer | Unterschrift | Firma
        let d = UserDefaults.standard
        let firma = [d.string(forKey: "an.firma"), d.string(forKey: "an.anschrift"), d.string(forKey: "an.plzort")]
            .compactMap { $0 }.filter { !$0.isEmpty }
        let block = firma
        let sy = pageH - bottom - 20 - 50
        let f13 = font(13), f12 = font(12)
        func centered(_ s: String, _ f: NSFont, cx: CGFloat, y: CGFloat) { doc.add(text(s, f, x: cx - width(s, f) / 2, y: y, w: 300)) }
        centered("Prüfer:", f13, cx: left + 44, y: sy)
        centered(val("pruefer"), f13, cx: left + 44, y: sy + 17)
        doc.add(text("Unterschrift:", f13, x: left + 1.97 * inch, y: sy + 2))
        for (i, l) in block.enumerated() { centered(l, f12, cx: left + 5.84 * inch, y: sy + CGFloat(i) * 14.5) }

        // ---------- Bilder ----------
        let bilder: [(NSImage, String)] = {
            guard let s = p[VP.key("bilder")], let dd = s.data(using: .utf8),
                  let r = try? JSONDecoder().decode([Remark].self, from: dd) else { return [] }
            return r.enumerated().compactMap { i, b in Remarks.imageURL(b).flatMap { NSImage(contentsOf: $0) }
                .map { ($0, (["B\(i + 1)", VP.photoCaption(b)].filter { !$0.isEmpty }).joined(separator: ": ")) } }
        }()
        if let first = bilder.first {
            doc.newPage()
            let bt = "Bilder", bf = font(48)
            doc.add(text(bt, bf, x: (pageW - width(bt, bf)) / 2 + 8, y: doc.y - 18, w: 300))
            let r = fit(first.0, CGRect(x: left + 30, y: doc.y + 50, width: contentW - 60, height: pageH - bottom - 30 - (doc.y + 50)))
            doc.add(drawImage(first.0, in: r))
            if !first.1.isEmpty { doc.add(text(first.1, font(11), x: r.minX, y: r.maxY + 4, w: r.width)) }
            // weitere Bilder: ganze Seiten ohne Kopf/Fuß, wie in der Vorlage als Raster (2 × 2)
            var rest = Array(bilder.dropFirst())
            while !rest.isEmpty {
                doc.newPage(); plain.insert(doc.pages.count - 1)
                let chunk = Array(rest.prefix(4)); rest.removeFirst(chunk.count)
                let m: CGFloat = 36, gap: CGFloat = 14, capH: CGFloat = 30
                let cw = (pageW - 2 * m - gap) / 2, ch = (pageH - 2 * m - gap) / 2
                for (i, b) in chunk.enumerated() {
                    let cx = m + CGFloat(i % 2) * (cw + gap), cy = m + CGFloat(i / 2) * (ch + gap)
                    let r = fit(b.0, CGRect(x: cx, y: cy, width: cw, height: ch - capH))
                    doc.add(drawImage(b.0, in: r))
                    if !b.1.isEmpty { doc.add(text(b.1, font(9.5), x: r.minX, y: r.maxY + 3, w: max(r.width, 160))) }
                }
            }
        }

        // ---------- Ausgabe ----------
        var mb = CGRect(x: 0, y: 0, width: pageW, height: pageH)
        guard let ctx = CGContext(url as CFURL, mediaBox: &mb, [kCGPDFContextTitle as String: "Verteiler Prüfung \(v.name)"] as CFDictionary)
        else { return false }
        let total = doc.pages.count
        let head = briefkopf
        for (i, ops) in doc.pages.enumerated() {
            ctx.beginPDFPage(nil)
            ctx.saveGState()
            ctx.translateBy(x: 0, y: pageH); ctx.scaleBy(x: 1, y: -1)
            if !plain.contains(i) {
                if let head {
                    let hw: CGFloat = 566, hh = hw * head.size.height / head.size.width
                    drawImage(head, in: CGRect(x: 14, y: 50, width: hw, height: hh))(ctx)
                }
                ctx.setStrokeColor(NSColor.black.cgColor); ctx.setLineWidth(0.5)
                ctx.move(to: CGPoint(x: left - 1, y: 147)); ctx.addLine(to: CGPoint(x: left + contentW, y: 147)); ctx.strokePath()
            }
            for op in ops { op(ctx) }
            if !plain.contains(i) {
                let fy = pageH - bottom + 4
                ctx.setStrokeColor(NSColor.black.cgColor); ctx.setLineWidth(0.5)
                ctx.move(to: CGPoint(x: left - 1, y: fy)); ctx.addLine(to: CGPoint(x: left + contentW, y: fy)); ctx.strokePath()
                text("Seite \(i + 1) von \(total)", font(11), x: left, y: fy + 2)(ctx)
                text("Datum: \(val("datum"))", font(11), x: left + 5.39 * inch, y: fy + 2)(ctx)
            }
            ctx.restoreGState()
            ctx.endPDFPage()
        }

        // ---------- Messwerte: Tabelle aus dem ETC-Protokoll (nur dieser Verteiler) ----------
        // ohne installierte ETC-Berichtsvorlage entfällt die Tabelle
        if ETCReport.available, v.children.contains(where: { $0.kind == .stromkreis || $0.kind == .rcd }) || v.kind == .stromkreis {
            var wrap = customer ?? Node(kind: .kunde, name: "")
            wrap.children = [v]
            let canvas = ETCReport.render(wrap, .stromkreis)
            ETCReport.drawPages(wrap, variant: .stromkreis, canvas: canvas, into: ctx, from: canvas.pages.count > 1 ? 1 : 0)
        }
        ctx.closePDF()
        return true
    }
}
