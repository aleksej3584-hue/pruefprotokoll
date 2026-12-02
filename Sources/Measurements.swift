import Foundation

/// Ein XML-Element, so wie es aus der ETC-/Gerätedatei kam (verlustfrei, für den Rück-Export).
/// Wird für Messungen (MEASUREMENT mit PARAMETER/RESULT) und Gerätemeldungen (REPORT) verwendet.
struct RawElement: Codable, Hashable {
    var name: String
    var attrs: [[String]] = []          // geordnete Paare [Name, Wert]
    var children: [RawElement] = []

    func attr(_ k: String) -> String? { attrs.first { $0.first == k }?.last }

    init(name: String, attrs: [[String]] = [], children: [RawElement] = []) {
        self.name = name; self.attrs = attrs; self.children = children
    }

    init(_ e: XMLElement) {
        name = e.name ?? ""
        attrs = (e.attributes ?? []).map { [$0.name ?? "", $0.stringValue ?? ""] }
        children = (e.children ?? []).compactMap { $0 as? XMLElement }.map { RawElement($0) }
    }

    var xml: XMLElement {
        let e = XMLElement(name: name)
        for a in attrs where a.count == 2 {
            e.addAttribute(XMLNode.attribute(withName: a[0], stringValue: a[1]) as! XMLNode)
        }
        for c in children { e.addChild(c.xml) }
        return e
    }

    /// Elemente, die keine Strukturobjekte sind, sondern Messdaten / Meldungen
    static func isRecord(_ tag: String) -> Bool {
        ["MEASUREMENT", "REPORT", "PARAMETER", "RESULT"].contains(tag) || tag.hasPrefix("SEQ")
    }
}

// MARK: - Auswertung der Gerätemessungen

/// Ein Messergebnis (RESULT) mit Zahlenwert in Grundeinheit
struct MeasResult: Identifiable {
    let id = UUID()
    let variable: String
    let raw: String          // z. B. ">500E+06"
    let value: Double?       // Zahl ohne Vergleichszeichen
    let prefix: String       // "<", ">" oder ""
    let unit: String
    let lower: String
    let upper: String
    let passed: Bool?
}

struct DeviceMeasurement: Identifiable {
    let id = UUID()
    let type: String
    let date: String
    let passed: Bool?
    let completed: Bool
    let params: [(String, String)]
    let results: [MeasResult]

    func result(_ v: String) -> MeasResult? { results.first { $0.variable == v } }

    /// Deutsche Bezeichnung der Messart
    var title: String { DeviceMeasurement.titles[type] ?? type }

    static let titles: [String: String] = [
        "ZLPE": "Schleifenimpedanz ZL-PE", "ZLN-IK": "Netzinnenimpedanz ZL-N / Ik", "ZLN": "Netzinnenimpedanz ZL-N",
        "RISO": "Isolationswiderstand", "RLO": "Niederohmmessung RLO", "RE": "Erdungswiderstand RE",
        "IDN-UIDN": "RCD Berührungsspannung UΔN", "IDN-ta": "RCD Auslösezeit tA", "IF-UIDN": "RCD Berührungsspannung (Rampe)",
        "IF-ID": "RCD Auslösestrom IΔ (Rampe)", "IDN": "RCD Prüfung IΔN", "IF": "RCD Rampe IF",
        "U": "Spannung", "ZST": "Standortisolation", "ZLN-dU": "Spannungsfall ΔU", "IZANGE": "Zangenstrom",
        "RCM": "RCM", "PRCD": "PRCD", "IMD": "Isolationsüberwachung", "REISO": "Erdungswiderstand (Iso)",
    ]
}

/// Gerätemeldung (REPORT), z. B. Fehler, Hinweis, Besichtigung
struct DeviceReport: Identifiable {
    let id = UUID()
    let type: String
    let text: String
    let date: String
    let passed: Bool?
}

enum DeviceData {
    static func bool(_ s: String?) -> Bool? {
        switch s?.lowercased() { case "true": return true; case "false": return false; default: return nil }
    }

    /// "445E+00" → 445, ">500E+06" → (">", 5e8), "---" → nil
    static func parse(_ s: String) -> (String, Double?) {
        var t = s.trimmingCharacters(in: .whitespaces)
        var prefix = ""
        while let c = t.first, "<>=≤≥".contains(c) { prefix.append(c); t.removeFirst() }
        return (prefix, Double(t.replacingOccurrences(of: ",", with: ".")))
    }

    static func measurements(_ n: Node) -> [DeviceMeasurement] {
        n.records.filter { $0.name == "MEASUREMENT" }.map { m in
            DeviceMeasurement(
                type: m.attr("type") ?? m.attr("txt") ?? "?",
                date: m.attr("testdate") ?? "",
                passed: bool(m.attr("passed")),
                completed: bool(m.attr("completed")) ?? true,
                params: m.children.filter { $0.name == "PARAMETER" }.map { ($0.attr("selectionlist") ?? "", $0.attr("value") ?? "") },
                results: m.children.filter { $0.name == "RESULT" }.map { r in
                    let raw = r.attr("value") ?? ""
                    let (p, v) = parse(raw)
                    return MeasResult(variable: r.attr("variable") ?? "", raw: raw, value: v, prefix: p,
                                      unit: r.attr("unit") ?? "", lower: r.attr("lowerlimit") ?? "",
                                      upper: r.attr("upperlimit") ?? "", passed: bool(r.attr("passed")))
                })
        }
    }

    static func reports(_ n: Node) -> [DeviceReport] {
        n.records.filter { $0.name == "REPORT" }.map {
            DeviceReport(type: $0.attr("type") ?? "", text: $0.attr("txt") ?? "", date: $0.attr("testdate") ?? "",
                         passed: bool($0.attr("passed")))
        }
    }

    /// Wert in Einheit mit passender Vorsilbe für die Anzeige, z. B. 0.516 Ohm → "516 mΩ"
    static func display(_ r: MeasResult) -> String {
        guard let v = r.value else { return r.raw }
        let unit = r.unit == "Ohm" ? "Ω" : r.unit
        let (scaled, pre): (Double, String) = {
            let a = abs(v)
            if a == 0 { return (v, "") }
            if a >= 1e6 { return (v / 1e6, "M") }
            if a >= 1e3 && unit == "Ω" { return (v / 1e3, "k") }
            if a < 1 && unit != "Ω" { return (v * 1e3, "m") }
            return (v, "")
        }()
        return "\(r.prefix)\(short(scaled)) \(pre)\(unit)"
    }

    static func short(_ v: Double) -> String {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "de_DE")
        f.maximumFractionDigits = abs(v) < 10 ? 3 : (abs(v) < 100 ? 2 : 0)
        f.minimumFractionDigits = 0
        return f.string(from: NSNumber(value: v)) ?? "\(v)"
    }

    static func limitText(_ r: MeasResult) -> String {
        func conv(_ s: String) -> String {
            guard !s.isEmpty else { return "" }
            let (p, v) = parse(s)
            guard let v else { return s }
            return display(MeasResult(variable: "", raw: s, value: v, prefix: p, unit: r.unit, lower: "", upper: "", passed: nil))
        }
        return [conv(r.lower), conv(r.upper)].filter { !$0.isEmpty }.joined(separator: " … ")
    }

    // MARK: Übernahme in die Felder der Maske

    /// Schlechtesten Wert je Messgröße in die Felder des Knotens schreiben (nur leere Felder,
    /// damit Handeingaben erhalten bleiben). Liefert den geänderten Knoten.
    static func fillFields(_ n: inout Node, overwrite: Bool = false) {
        let ms = measurements(n).filter { $0.completed }
        guard !ms.isEmpty else { return }
        func all(_ v: String) -> [MeasResult] { ms.flatMap { $0.results.filter { $0.variable == v && $0.value != nil } } }
        func set(_ key: String, _ value: String?) {
            guard let value else { return }
            if overwrite || (n.props[key] ?? "").isEmpty { n.props[key] = value }
        }
        func worstMax(_ v: String) -> MeasResult? { all(v).max { $0.value! < $1.value! } }
        func worstMin(_ v: String) -> MeasResult? { all(v).min { $0.value! < $1.value! } }
        func num(_ r: MeasResult?, scale: Double = 1, digits: Int = 2) -> String? {
            guard let r, let v = r.value else { return nil }
            return r.prefix + fmt(v * scale, digits)
        }

        switch n.kind {
        case .stromkreis:
            set("zs", num(worstMax("ZLPE"), digits: 3))
            // Ik aus der ZL-PE-Messung (Abschaltbedingung), sonst aus ZL-N
            let ikPE = ms.filter { $0.type == "ZLPE" }.compactMap { $0.result("IK") }.filter { $0.value != nil }
            set("ik", num(ikPE.min { $0.value! < $1.value! }, digits: 0))
            set("zln", num(worstMax("ZLN"), digits: 3))
            let ikLN = ms.filter { $0.type.hasPrefix("ZLN") }.compactMap { $0.result("IK") }.filter { $0.value != nil }
            set("ikln", num(ikLN.min { $0.value! < $1.value! }, digits: 0))
            set("riso", num(worstMin("RISO"), scale: 1e-6, digits: 2))
            set("rlo", num(worstMax("RLO"), digits: 2))
            set("re", num(worstMax("RE"), digits: 2))
            // Netzspannung aus der letzten Messung (das Gerät misst sie bei jeder Netzmessung mit)
            if let u = ms.last(where: { $0.result("ULN")?.value != nil })?.result("ULN") { set("uln", num(u, digits: 0)) }
        case .rcd:
            set("ia", num(worstMax("ID"), scale: 1e3, digits: 1))
            set("ta", num(worstMax("ta"), scale: 1e3, digits: 0))
            set("ul", num(worstMax("UIDN"), digits: 1))
        default:
            break
        }
    }

    /// Prüfdatum (spätestes Messdatum) und Gerät aus einem Teilbaum
    static func latestDate(_ n: Node) -> String? {
        let f = DateFormatter(); f.dateFormat = "dd.MM.yyyy HH:mm:ss"
        let dates = n.allNodes.flatMap { $0.records }.compactMap { $0.attr("testdate") }.compactMap { f.date(from: $0) }
        guard let d = dates.max() else { return nil }
        let o = DateFormatter(); o.dateFormat = "dd.MM.yyyy"
        return o.string(from: d)
    }

    static func earliestDate(_ n: Node) -> String? {
        let f = DateFormatter(); f.dateFormat = "dd.MM.yyyy HH:mm:ss"
        let dates = n.allNodes.flatMap { $0.records }.compactMap { $0.attr("testdate") }.compactMap { f.date(from: $0) }
        guard let d = dates.min() else { return nil }
        let o = DateFormatter(); o.dateFormat = "dd.MM.yyyy"
        return o.string(from: d)
    }
}
