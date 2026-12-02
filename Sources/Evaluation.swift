import Foundation

enum Status {
    case ok, fail, open

    var text: String {
        switch self {
        case .ok: return "i.O."
        case .fail: return "n.i.O."
        case .open: return "offen"
        }
    }
}

struct Check: Identifiable {
    let id = UUID()
    let label: String
    let value: String
    let limit: String
    let status: Status
}

/// Zahl aus Eingabe lesen ("1,5", ">999", " 0.3 ")
func num(_ s: String?) -> Double? {
    guard var s = s else { return nil }
    s = s.replacingOccurrences(of: ",", with: ".")
        .trimmingCharacters(in: CharacterSet(charactersIn: "<>≥≤= ").union(.whitespaces))
    return Double(s)
}

func fmt(_ v: Double, _ digits: Int = 2) -> String {
    String(format: "%.\(digits)f", v).replacingOccurrences(of: ".", with: ",")
}

/// Vereinfachte Bewertung nach DIN VDE 0100-600.
/// Die Verantwortung für die Beurteilung bleibt bei der prüfenden Elektrofachkraft.
enum Eval {
    static let u0 = 230.0

    static func checks(for node: Node) -> [Check] {
        switch node.kind {
        case .stromkreis: return circuit(node)
        case .rcd: return rcd(node)
        default: return []
        }
    }

    static func status(of checks: [Check]) -> Status {
        if checks.isEmpty { return .open }
        if checks.contains(where: { $0.status == .fail }) { return .fail }
        if checks.contains(where: { $0.status == .open }) { return .open }
        return .ok
    }

    static func status(of node: Node) -> Status { status(of: checks(for: node)) }

    /// Gesamtstatus eines Teilbaums (alle RCDs und Stromkreise darin)
    static func subtreeStatus(_ node: Node) -> Status {
        let items = node.allNodes.filter { $0.kind == .rcd || $0.kind == .stromkreis }
        if items.isEmpty { return .open }
        let s = items.map { status(of: $0) }
        if s.contains(.fail) { return .fail }
        if s.contains(.open) { return .open }
        return .ok
    }

    static func ioCheck(_ label: String, _ v: String?) -> Check {
        switch v {
        case "i.O.": return Check(label: label, value: "i.O.", limit: "ohne Mängel", status: .ok)
        case "n.i.O.": return Check(label: label, value: "n.i.O.", limit: "ohne Mängel", status: .fail)
        default: return Check(label: label, value: "—", limit: "ohne Mängel", status: .open)
        }
    }

    /// Faktor für den Abschaltstrom Ia = k · In (Leitungsschutzschalter)
    static func tripFactor(_ char: String?) -> Double? {
        switch char {
        case "B", "B/L", "L": return 5
        case "C", "C/G", "G": return 10
        case "D": return 20
        case "K": return 14
        case "Z": return 3
        default: return nil   // Schmelzsicherungen u. a.: keine einfache Faustformel
        }
    }

    static func circuit(_ n: Node) -> [Check] {
        let p = n.props
        var c: [Check] = []

        c.append(ioCheck("Besichtigung", p["sicht"]))

        if let r = num(p["rlo"]) {
            c.append(Check(label: "Schutzleiterwiderstand RLO", value: "\(fmt(r)) Ω",
                           limit: "≤ 1,00 Ω (Richtwert)", status: r <= 1.0 ? .ok : .fail))
        } else {
            c.append(Check(label: "Schutzleiterwiderstand RLO", value: "—", limit: "≤ 1,00 Ω (Richtwert)", status: .open))
        }

        if let r = num(p["riso"]) {
            let shown = (p["riso"] ?? "").contains(">") ? "> \(fmt(r, 0))" : fmt(r)
            c.append(Check(label: "Isolationswiderstand RISO", value: "\(shown) MΩ",
                           limit: "≥ 1,00 MΩ (500 V DC)", status: r >= 1.0 ? .ok : .fail))
        } else {
            c.append(Check(label: "Isolationswiderstand RISO", value: "—", limit: "≥ 1,00 MΩ (500 V DC)", status: .open))
        }

        let zs = num(p["zs"])
        let ik = num(p["ik"]) ?? zs.flatMap { $0 > 0 ? u0 / $0 : nil }
        if let k = tripFactor(p["char"]), let inn = num(p["inenn"]) {
            let ia = k * inn
            let limit = "Ik ≥ \(fmt(ia, 0)) A  (Zs ≤ \(fmt(u0 / ia)) Ω)"
            if let ik = ik {
                var v = "Ik = \(fmt(ik, 0)) A"
                if let zs = zs { v += ", Zs = \(fmt(zs)) Ω" }
                c.append(Check(label: "Abschaltbedingung (\(p["char"] ?? "")\(p["inenn"] ?? ""))",
                               value: v, limit: limit, status: ik >= ia ? .ok : .fail))
            } else {
                c.append(Check(label: "Abschaltbedingung", value: "—", limit: limit, status: .open))
            }
        } else if let lim = deviceIkLimit(n), let ik = ik {
            // Schmelzsicherungen u. a.: Grenzwert so übernehmen, wie ihn das Prüfgerät berechnet hat
            c.append(Check(label: "Abschaltbedingung (\(p["char"] ?? "")\(p["inenn"] ?? ""))",
                           value: "Ik = \(fmt(ik, 0)) A", limit: "Ik ≥ \(fmt(lim, 0)) A (Grenzwert Prüfgerät)",
                           status: ik >= lim ? .ok : .fail))
        } else {
            c.append(Check(label: "Abschaltbedingung", value: "—",
                           limit: "Charakteristik und Nennstrom angeben", status: .open))
        }

        c.append(ioCheck("Erprobung", p["erprobung"]))
        if let d = p["drehfeld"], d == "rechts" || d == "links" {
            c.append(Check(label: "Drehfeld", value: d, limit: "rechts", status: d == "rechts" ? .ok : .fail))
        }
        if let d = deviceCheck(n) { c.append(d) }
        return c
    }

    /// Untergrenze für Ik, wie sie das Prüfgerät bei der Messung angegeben hat (z. B. ">120E+00")
    static func deviceIkLimit(_ n: Node) -> Double? {
        let lims = DeviceData.measurements(n).compactMap { $0.result("IK") }
            .compactMap { DeviceData.parse($0.lower).1 }
        return lims.max()
    }

    /// Bewertung durch das Prüfgerät selbst (passed-Kennzeichen der Messungen)
    static func deviceCheck(_ n: Node) -> Check? {
        let ms = DeviceData.measurements(n)
        guard !ms.isEmpty else { return nil }
        let failed = ms.filter { $0.passed == false }
        if failed.isEmpty {
            return Check(label: "Bewertung Prüfgerät", value: "\(ms.count) Messung(en) bestanden",
                         limit: "Grenzwerte des Geräts", status: .ok)
        }
        let text = failed.map { m -> String in
            let bad = m.results.filter { $0.passed == false }.map { "\($0.variable) \(DeviceData.display($0))" }
            return bad.isEmpty ? m.title : "\(m.title) (\(bad.joined(separator: ", ")))"
        }.joined(separator: "; ")
        return Check(label: "Bewertung Prüfgerät", value: "nicht bestanden: " + text,
                     limit: "Grenzwerte des Geräts", status: .fail)
    }

    static func rcd(_ n: Node) -> [Check] {
        let p = n.props
        var c: [Check] = []
        let idn = num(p["idn"])
        let selective = (p["typ"] ?? "").hasSuffix("S") || (p["art"] ?? "").contains("Selektiv")
            || (p["art"] ?? "") == "SRCD"
        let maxT = selective ? 500.0 : 300.0

        if let idn = idn, let ia = num(p["ia"]) {
            c.append(Check(label: "Auslösestrom IΔ", value: "\(fmt(ia, 1)) mA",
                           limit: "\(fmt(idn * 0.5, 1)) … \(fmt(idn, 0)) mA",
                           status: (ia >= idn * 0.5 && ia <= idn) ? .ok : .fail))
        } else {
            c.append(Check(label: "Auslösestrom IΔ", value: "—", limit: "0,5 … 1 × IΔN", status: .open))
        }

        if let ta = num(p["ta"]) {
            c.append(Check(label: "Auslösezeit tA (bei IΔN)", value: "\(fmt(ta, 1)) ms",
                           limit: "≤ \(fmt(maxT, 0)) ms", status: ta <= maxT ? .ok : .fail))
        } else {
            c.append(Check(label: "Auslösezeit tA (bei IΔN)", value: "—", limit: "≤ \(fmt(maxT, 0)) ms", status: .open))
        }

        if let ul = num(p["ul"]) {
            c.append(Check(label: "Berührungsspannung UΔN", value: "\(fmt(ul, 1)) V",
                           limit: "≤ 50 V", status: ul <= 50 ? .ok : .fail))
        } else {
            c.append(Check(label: "Berührungsspannung UΔN", value: "—", limit: "≤ 50 V", status: .open))
        }

        c.append(ioCheck("Prüftaste", p["taste"]))
        if let d = deviceCheck(n) { c.append(d) }
        return c
    }
}
