import AppKit

/// Ein Element der Berichtsvorlage (Positionen in cm)
struct LayoutItem: Codable {
    enum Kind: String, Codable { case text, rect, line, image, table }
    var kind: Kind
    var group = ""
    var x = 0.0, y = 0.0, w = 0.0, h = 0.0
    var value = ""
    var size = 10.0
    var bold = false
    var family = "Arial"
    var align = "Left"
    var valign = "Top"
    var bg = ""
    var color = "Black"
    var border: [Double] = [0, 0, 0, 0]          // oben, links, unten, rechts (pt)
    var borderColor: [String] = ["Black", "Black", "Black", "Black"]
    var pad: [Double] = [0, 0, 0, 0]              // links, oben, rechts, unten (pt)
    var vertical = false
    var hidden = ""
    var name = ""
}

/// Layout der installierten ETC-Berichtsvorlage je Variante (leer, solange keine gefunden wurde)
extension ProtocolVariant {
    var items: [LayoutItem] { self == .stromkreis ? ETCLayout.stkr : ETCLayout.bm }
    var columns: [Double] { self == .stromkreis ? ETCLayout.table1 : ETCLayout.table1_bm }
}

@MainActor
enum ETCReport {
    static let cm: CGFloat = 72.0 / 2.54
    static let pageW = 21.0, pageH = 29.7
    static let footerH = 0.84979
    static let contentBottom = 29.7 - 0.84979 - 0.2
    static let topStart = 0.5

    /// Ist eine ETC-Berichtsvorlage vorhanden? Ohne sie kann dieses Protokoll nicht erzeugt werden.
    static var available: Bool { ETCLayout.available }

    // MARK: Parameter (Felder der Berichtsvorlage)

    static func parameters(_ c: Node, _ variant: ProtocolVariant = .betriebsmittel) -> [String: String] {
        let p = c.props
        let d = UserDefaults.standard
        func s(_ k: String) -> String { p[k] ?? "" }
        var P: [String: String] = [
            "pruefprotokoll_text": "Prüfprotokoll", "ok": "OK", "nicht_ok": "Nicht ok", "ja": "Ja", "nein": "Nein",
            "UC_PA_BASE_Stammdaten": "Stammdaten", "UC_PA_BASE_Anlage": "Anlage", "UC_PA_BASE_Prüfung": "Prüfung",
            "UC_PA_BASE_Besichtigung": "Besichtigung", "UC_PA_BASE_Erprobung": "Erprobung",
            "UC_PA_BASE_Protokollierung": "Protokollierung", "UC_PA_VDE0100_Messwerte": "Messwerte",
            "UC_PA_VDE0100_DeviceReports": "Dokumentationstexte", "UC_PA_BASE_Bemerkungen": "Bemerkungen",
            "label_Stammdaten_ProtokollNR": "Protokoll Nr.", "label_Stammdaten_KundenNR": "Kunden Nr.",
            "label_Stammdaten_AuftragsNR": "Auftrags Nr.", "label_Stammdaten_Kunde_Name": "Kunde",
            "label_Stammdaten_Auftragnehmer_Name": "Auftragnehmer", "label_Stammdaten_Kunde_Beauftragter": "Beauftragter",
            "label_Stammdaten_Auftragnehmer_Prüfer": "Prüfer",
            "label_Anlage_Anlage": "Anlage", "label_Anlage_Zählernummer": "Zählernummer",
            "label_Anlage_Zählerstand": "Zählerstand (kWh)", "label_Anlage_Netz": "Netzgrößen",
            "label_Anlage_Netzform": "Netzform", "label_Anlage_EVU": "VNB (EVU)",
            "label_Prüfung_Beginn": "Beginn der Prüfung:", "label_Prüfung_Ende": "Ende der Prüfung:",
            "groupBox_Prüfung_Grund": "Grund der Prüfung", "groupBox_Prüfung_Durchgeführt_Nach": "Durchgeführt nach:",
            "groupBox_Prüfung_Messgeräte": "Verwendete Messgeräte nach EN 61557 / VDE 0413",
            "label_Protokoll_1": Checklist.protokollierung.items[0], "label_Protokoll_2": Checklist.protokollierung.items[1],
            "label_Protokoll_3": Checklist.protokollierung.items[2], "label_Protokoll_4": Checklist.protokollierung.items[3],
            "label_Protokoll_5": Checklist.protokollierung.items[4],
            "groupBox_Protokoll_Nächste_Prüfung": "Nächste Prüfung", "label_Protokoll_Prüfintervall": "Prüfzyklus (Monate):",
            "label_Protokoll_Termin_Instandsetzung": "Mängel sind bis zum folgenden Termin instandzusetzen",
            "label_Protoll_Bemerkung": "Bemerkung:", "groupBox_Protokoll_Unterschrift": "Unterschrift",
            "label_Protokoll_Ort": "Ort", "label_Protokoll_Datum": "Datum",
            "label_Messwerte_RE": "Erdungswiderstand (Re):",
            "dt_01_dc_01_name": "Nr.", "dt_01_dc_02_name": "Stromkreis", "dt_01_dc_03_name": "Leitungsart",
            "dt_01_dc_04_name": "Leiteranzahl", "dt_01_dc_05_name": "Leiterquerschnitt", "dt_01_dc_06_name": "Charakteristik",
            "dt_01_dc_07_name": "Nennstrom", "dt_01_dc_08_name": "ZS_IK", "dt_01_dc_09_name": "ZI_IK", "dt_01_dc_10_name": "RISO",
            "dt_01_dc_11_name": "RCD_IN", "dt_01_dc_12_name": "RCD_IDN", "dt_01_dc_13_name": "IF_ID", "dt_01_dc_14_name": "IDN_TA",
            "dt_01_dc_15_name": "IF_UB", "dt_01_dc_16_name": "RLO", "dt_01_dc_17_name": "Bestanden",
            "dt_01_dc_18_name": "Nr.", "dt_01_dc_19_name": "Objekt", "dt_01_dc_20_name": "Dokumentationstext",
            "dt_01_dc_21_name": "Art", "dt_01_dc_22_name": "Bewertung",
            "unterschrift_kunde_file": "", "unterschrift_file": "",
            "checkBox_Protokoll_Kein_Datum": "", "Param_Anzahl_Ausführungen": "",
        ]
        if variant == .stromkreis {
            // In der Stromkreis-Vorlage stehen die Bezeichnungen mit Doppelpunkt
            for k in ["label_Stammdaten_ProtokollNR", "label_Stammdaten_KundenNR", "label_Stammdaten_AuftragsNR",
                      "label_Stammdaten_Kunde_Name", "label_Stammdaten_Auftragnehmer_Name", "label_Stammdaten_Kunde_Beauftragter",
                      "label_Stammdaten_Auftragnehmer_Prüfer", "label_Anlage_Anlage", "label_Anlage_Zählernummer",
                      "label_Anlage_Zählerstand", "label_Anlage_Netzform", "groupBox_Prüfung_Grund"] {
                P[k] = (P[k] ?? "") + ":"
            }
            P["label_Anlage_Netz"] = "Netz:"
            P["label_Anlage_EVU"] = "VNB/EVU:"
            P["groupBox_Prüfung_Messgeräte"] = "Verwendete Messgeräte:"
        }
        P["textBox_Stammdaten_ProtokollNR"] = s("protokollnr")
        P["textBox_Stammdaten_KundenNR"] = p["etc.id"].flatMap { $0.isEmpty ? nil : $0 } ?? "C" + String(format: "%07d", Int(s("ident")) ?? 0)
        P["textBox_Stammdaten_AuftragsNR"] = s("auftrag")
        P["textBox_Stammdaten_Kunde_Name"] = c.name
        P["textBox_Stammdaten_Kunde_Anschrift"] = s("adresse")
        P["textBox_Stammdaten_Kunde_Ort"] = [s("plz"), s("ort")].filter { !$0.isEmpty }.joined(separator: " ")
        P["textBox_Stammdaten_Kunde_Ansprechpartner"] = s("ansprechpartner")
        P["textBox_Stammdaten_Auftragnehmer_Name"] = d.string(forKey: "an.firma") ?? ""
        P["textBox_Stammdaten_Auftragnehmer_Anschrift"] = d.string(forKey: "an.anschrift") ?? ""
        P["textBox_Stammdaten_Auftragnehmer_Ort"] = d.string(forKey: "an.plzort") ?? ""
        P["textBox_Stammdaten_Auftragnehmer_Prüfer"] = s("pruefer")
        P["textBox_Anlage_Anlage"] = s("anlage")
        P["textBox_Anlage_Zählernummer"] = s("zaehlernr")
        P["textBox_Anlage_Zählerstand"] = s("zaehlerstand")
        P["textBox_Anlage_Netz_V"] = s("spannung")
        P["textBox_Anlage_Netz_Hz"] = s("frequenz").isEmpty ? "50" : s("frequenz")
        P["textBox_Anlage_EVU"] = s("evu")
        for (i, f) in ["TN-C", "TN-S", "TN-C-S", "TT", "IT"].enumerated() {
            P["checkBox_Anlage_NetzForm_\(i + 1)"] = s("netz") == f ? "X" : ""
        }
        P["dateTimePicker_Prüfung_Beginn"] = s("beginn").isEmpty ? s("datum") : s("beginn")
        P["dateTimePicker_Prüfung_Ende"] = s("ende").isEmpty ? s("datum") : s("ende")
        P["label_Prüfung_Grund"] = s("pruefgrund")
        P["label_Prüfung_Durchgeführt_Nach"] = s("norm")
        P["label_Prüfung_Messgerät"] = s("messgeraet")
        for (i, item) in Checklist.protokollierung.items.enumerated() {
            let v = p[Checklist.key(.protokollierung, item)] ?? ""
            P["radioButton_Protokoll_OK_\(i + 1)"] = v == "ja" ? "X" : ""
            P["radioButton_Protokoll_nOK_\(i + 1)"] = v == "nein" ? "X" : ""
        }
        P["dateTimePicker_Protokoll_Nächste_Prüfung"] = s("naechste")
        P["textBox_Protokoll_Zyklus"] = s("zyklus")
        P["checkBox_Protokoll_Termin_Instandsetzung"] = s("instandsetzung").isEmpty ? "" : "X"
        P["dateTimePicker_Protokoll_Termin_Instandsetzung"] = s("instandsetzung")
        P["textBox_Protokoll_Bemerkung"] = s("bemerkung")
        P["textBox_Protokoll_Ort"] = s("protokollort")
        P["dateTimePicker_Protokoll_Datum"] = s("ende").isEmpty ? s("datum") : s("ende")
        // Erdungswiderstand: schlechtester gemessener Wert
        let re = c.allNodes.flatMap { DeviceData.measurements($0) }.filter { $0.type == "RE" }.flatMap { $0.results.filter { $0.variable == "RE" && $0.value != nil } }
            .max { $0.value! < $1.value! }
        P["Param_ms_RE_mw_re"] = re.map { " " + etcValue($0.raw, $0.unit) }
            ?? c.allNodes.compactMap { $0.props["re"].flatMap { $0.isEmpty ? nil : " \($0) Ohm" } }.first
            ?? c.allNodes.compactMap { $0.props["vp.erdung"].flatMap { $0.isEmpty ? nil : " \($0) mOhm" } }.first ?? ""
        P["bemerkungstexte_hidden"] = Remarks.list(c).isEmpty ? "True" : "False"
        P["dokumentationstexte_hidden"] = c.allNodes.contains { !DeviceData.reports($0).isEmpty } ? "False" : "True"
        return P
    }

    /// Messwert aus dem Gerätewert ableiten: "516E-03" Ohm → "516 mOhm"
    static func etcValue(_ raw: String, _ unit: String) -> String {
        var t = raw.trimmingCharacters(in: .whitespaces)
        var cmp = ""
        while let ch = t.first, "<>=".contains(ch) { cmp.append(ch); t.removeFirst() }
        let parts = t.uppercased().split(separator: "E")
        guard parts.count == 2, let exp = Int(parts[1]) else { return raw + (unit.isEmpty ? "" : " " + unit) }
        let prefix: String
        switch exp {
        case -9: prefix = "n"
        case -6: prefix = "µ"
        case -3: prefix = "m"
        case 0: prefix = ""
        case 3: prefix = "k"
        case 6: prefix = "M"
        case 9: prefix = "G"
        default:
            let v = (Double(parts[0]) ?? 0) * pow(10, Double(exp))
            return cmp + DeviceData.short(v) + " " + unit
        }
        return cmp + String(parts[0]).replacingOccurrences(of: ".", with: ",") + " " + prefix + unit
    }

    // MARK: Messwerttabelle

    struct Row { var cells: [String]; var bold: Bool; var passed: String }

    static func measurementRows(_ customer: Node, _ variant: ProtocolVariant = .betriebsmittel) -> [Row] {
        var rows: [Row] = []
        func worst(_ n: Node, _ type: (String) -> Bool, _ v: String, max: Bool) -> MeasResult? {
            let all = DeviceData.measurements(n).filter { type($0.type) }.flatMap { $0.results.filter { $0.variable == v && $0.value != nil } }
            return max ? all.max { $0.value! < $1.value! } : all.min { $0.value! < $1.value! }
        }
        func pair(_ a: MeasResult?, _ b: MeasResult?) -> String {
            [a.map { etcValue($0.raw, $0.unit) }, b.map { etcValue($0.raw, $0.unit) }].compactMap { $0 }.joined(separator: " / ")
        }
        // Handeingaben mit passender Einheit darstellen: 0,068 Ohm → 68 mOhm, 3370 A → 3,37 kA, 0,003 MOhm → 3 kOhm
        func manual(_ v: String?, _ unit: String) -> String {
            guard var t = v?.trimmingCharacters(in: .whitespaces), !t.isEmpty else { return "" }
            var cmp = ""
            while let ch = t.first, "<>=".contains(ch) { cmp.append(ch); t.removeFirst() }
            t = t.trimmingCharacters(in: .whitespaces)
            guard let x = Double(t.replacingOccurrences(of: ",", with: ".")) else { return "\(v!) \(unit)" }
            var val = x, u = unit
            switch unit {
            case "Ohm" where x > 0 && x < 1: val = x * 1000; u = "mOhm"
            case "A" where x >= 1000: val = x / 1000; u = "kA"
            case "MOhm" where x > 0 && x < 1: val = x * 1000; u = "kOhm"
            default: break
            }
            var s = String(format: "%.2f", val).replacingOccurrences(of: ".", with: ",")
            while s.contains(","), s.hasSuffix("0") { s.removeLast() }
            if s.hasSuffix(",") { s.removeLast() }
            return (cmp.isEmpty ? "" : cmp + " ") + s + " " + u
        }
        func passText(_ n: Node) -> String {
            // Bewertung des Prüfgeräts; ohne Gerätemessung die eigene Bewertung
            let ms = DeviceData.measurements(n)
            if !ms.isEmpty { return ms.contains { $0.passed == false } ? "Nein" : "Ja" }
            // ohne Gerätemessung: Bewertung der eingetragenen Werte (offene Punkte zählen nicht, wie beim Gerät)
            let done = Eval.checks(for: n).filter { $0.status != .open }
            if done.contains(where: { $0.status == .fail }) { return "Nein" }
            return done.isEmpty ? "" : "Ja"
        }
        func circuitRow(_ n: Node) -> Row {
            let p = n.props
            var zs = pair(worst(n, { $0 == "ZLPE" }, "ZLPE", max: true), worst(n, { $0 == "ZLPE" }, "IK", max: false))
            if zs.isEmpty { zs = [manual(p["zs"], "Ohm"), manual(p["ik"], "A")].filter { !$0.isEmpty }.joined(separator: " / ") }
            var zi = pair(worst(n, { $0.hasPrefix("ZLN") }, "ZLN", max: true), worst(n, { $0.hasPrefix("ZLN") }, "IK", max: false))
            if zi.isEmpty { zi = [manual(p["zln"], "Ohm"), manual(p["ikln"], "A")].filter { !$0.isEmpty }.joined(separator: " / ") }
            let riso = worst(n, { $0 == "RISO" }, "RISO", max: false).map { etcValue($0.raw, $0.unit) } ?? manual(p["riso"], "MOhm")
            let rlo = worst(n, { $0 == "RLO" }, "RLO", max: true).map { etcValue($0.raw, $0.unit) } ?? manual(p["rlo"], "Ohm")
            var q = (p["querschnitt"] ?? "").replacingOccurrences(of: ",", with: ".")
            if let pe = p["pe"], !pe.isEmpty { q += " / PE " + pe.replacingOccurrences(of: ",", with: ".") }
            return Row(cells: [p["nr"] ?? "", n.name, p["leitung"] ?? "", p["adern"] ?? "", q, p["char"] ?? "",
                               (p["inenn"] ?? "").isEmpty ? "" : (p["inenn"]! + "A"), zs, zi, riso, "", "", "", "", "", rlo, passText(n)],
                       bold: false, passed: passText(n))
        }
        func rcdRow(_ n: Node) -> Row {
            let p = n.props
            let id = worst(n, { $0.hasPrefix("IF") }, "ID", max: true).map { etcValue($0.raw, $0.unit) } ?? manual(p["ia"], "mA")
            let ta = worst(n, { $0 == "IDN-ta" }, "ta", max: true).map { etcValue($0.raw, $0.unit) } ?? manual(p["ta"], "ms")
            let ub = worst(n, { $0.hasSuffix("UIDN") }, "UIDN", max: true).map { etcValue($0.raw, $0.unit) } ?? manual(p["ul"], "V")
            return Row(cells: ["", n.name, "", "", "", "", "", "", "", "",
                               (p["inenn"] ?? "").isEmpty ? "" : p["inenn"]! + "A", (p["idn"] ?? "").isEmpty ? "" : p["idn"]! + "mA",
                               id, ta, ub, "", passText(n)], bold: true, passed: passText(n))
        }
        func walk(_ n: Node) {
            switch n.kind {
            case .verteiler:
                rows.append(Row(cells: ["", n.name] + Array(repeating: "", count: 15), bold: true, passed: ""))
                for c in n.children { walk(c) }
            case .rcd:
                rows.append(rcdRow(n))
                for c in n.children { walk(c) }
            case .stromkreis:
                rows.append(circuitRow(n))
                if variant == .betriebsmittel {
                    for b in n.children where b.kind == .betriebsmittel {
                        let p = b.props
                        let q = (p["querschnitt"] ?? "").replacingOccurrences(of: ",", with: ".")
                        let name = [b.name, p["typ"] ?? "", p["ort"] ?? ""].filter { !$0.isEmpty }.joined(separator: " – ")
                        rows.append(Row(cells: ["", name, p["leitung"] ?? "", p["adern"] ?? "", q] + Array(repeating: "", count: 12),
                                        bold: true, passed: ""))
                    }
                }
            default:
                for c in n.children { walk(c) }
            }
        }
        walk(customer)
        return rows
    }

    // MARK: Zeichnen

    final class Canvas {
        var pages: [[(CGContext) -> Void]] = [[]]
        func add(_ page: Int, _ op: @escaping (CGContext) -> Void) {
            while pages.count <= page { pages.append([]) }
            pages[page].append(op)
        }
    }

    static func color(_ name: String) -> NSColor {
        switch name.lowercased() {
        case "gainsboro": return NSColor(calibratedRed: 220 / 255, green: 220 / 255, blue: 220 / 255, alpha: 1)
        case "whitesmoke": return NSColor(calibratedWhite: 245 / 255, alpha: 1)
        case "silver": return NSColor(calibratedWhite: 192 / 255, alpha: 1)
        case "white": return .white
        case "red": return NSColor(calibratedRed: 1, green: 0, blue: 0, alpha: 1)
        case "green": return NSColor(calibratedRed: 0, green: 128 / 255, blue: 0, alpha: 1)
        case "#000000", "black", "": return .black
        default: return .black
        }
    }

    static func font(_ family: String, _ size: Double, bold: Bool) -> NSFont {
        let name = family == "Arial Black" ? "Arial-Black" : (bold ? "Arial-BoldMT" : "ArialMT")
        return NSFont(name: name, size: size) ?? (bold ? .boldSystemFont(ofSize: size) : .systemFont(ofSize: size))
    }

    static func attributed(_ s: String, _ it: LayoutItem, colorName: String? = nil) -> NSAttributedString {
        let ps = NSMutableParagraphStyle()
        ps.alignment = it.align == "Center" ? .center : (it.align == "Right" ? .right : .left)
        ps.lineBreakMode = s.contains(where: { $0 == " " || $0 == "-" || $0 == "/" }) ? .byWordWrapping : .byClipping
        return NSAttributedString(string: s, attributes: [
            .font: font(it.family, it.size, bold: it.bold), .foregroundColor: color(colorName ?? it.color), .paragraphStyle: ps,
        ])
    }

    /// Höhe (cm), die ein Text in einem Feld braucht (CanGrow)
    static func neededHeight(_ s: String, _ it: LayoutItem) -> Double {
        guard !s.isEmpty else { return it.h }
        let width = (it.vertical ? it.h : it.w) * cm - (it.pad[0] + it.pad[2])
        let r = attributed(s, it).boundingRect(with: NSSize(width: max(width, 1), height: 10000),
                                              options: [.usesLineFragmentOrigin, .usesFontLeading])
        return (ceil(r.height) + it.pad[1] + it.pad[3]) / cm
    }

    /// Zeichnet ein Textfeld (Koordinaten in cm, Ursprung oben links)
    static func drawText(_ ctx: CGContext, _ s: String, _ it: LayoutItem, x: Double, y: Double, w: Double, h: Double,
                         colorName: String? = nil) {
        let rect = CGRect(x: x * cm, y: y * cm, width: w * cm, height: h * cm)
        if !it.bg.isEmpty {
            ctx.setFillColor(color(it.bg).cgColor)
            ctx.fill(rect)
        }
        drawBorder(ctx, rect, it.border, it.borderColor)
        guard !s.isEmpty else { return }
        let a = attributed(s, it, colorName: colorName)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
        if it.vertical {
            // Text von oben nach unten gelesen (WritingMode Vertical der Vorlage)
            let innerW = rect.height - it.pad[1] - it.pad[3]
            let tr = a.boundingRect(with: NSSize(width: innerW, height: 10000), options: [.usesLineFragmentOrigin])
            ctx.saveGState()
            ctx.translateBy(x: rect.maxX, y: rect.minY)
            ctx.rotate(by: .pi / 2)
            // nach dem Drehen: x läuft nach unten, y nach links; Text links in der Spalte
            let xOff = rect.width - it.pad[0] - ceil(tr.height)
            a.draw(with: CGRect(x: it.pad[1], y: max(it.pad[2], xOff), width: innerW, height: rect.width),
                   options: [.usesLineFragmentOrigin])
            ctx.restoreGState()
        } else {
            let inner = rect.insetBy(dx: 0, dy: 0)
            let avail = CGRect(x: inner.minX + it.pad[0], y: inner.minY + it.pad[1],
                               width: inner.width - it.pad[0] - it.pad[2], height: inner.height - it.pad[1] - it.pad[3])
            let tr = a.boundingRect(with: NSSize(width: avail.width, height: 10000), options: [.usesLineFragmentOrigin, .usesFontLeading])
            var y0 = avail.minY
            if it.valign == "Middle" { y0 = avail.minY + max(0, (avail.height - tr.height) / 2) }
            if it.valign == "Bottom" { y0 = avail.maxY - tr.height }
            a.draw(with: CGRect(x: avail.minX, y: y0, width: avail.width, height: max(avail.height, min(tr.height, avail.height + 2))),
                   options: [.usesLineFragmentOrigin, .usesFontLeading, .truncatesLastVisibleLine])
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    static func drawBorder(_ ctx: CGContext, _ r: CGRect, _ w: [Double], _ c: [String]) {
        let sides: [(CGPoint, CGPoint)] = [
            (CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY)),
            (CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.minX, y: r.maxY)),
            (CGPoint(x: r.minX, y: r.maxY), CGPoint(x: r.maxX, y: r.maxY)),
            (CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.maxX, y: r.maxY)),
        ]
        for i in 0..<4 where w[i] > 0 {
            ctx.setStrokeColor(color(c[i]).cgColor)
            ctx.setLineWidth(w[i])
            ctx.move(to: sides[i].0); ctx.addLine(to: sides[i].1); ctx.strokePath()
        }
    }

    static func eval(_ expr: String, _ P: [String: String], page: Int = 0, total: Int = 0) -> String {
        if expr.contains("Globals.PageNumber") { return "\(page) / \(total)" }
        guard expr.contains("Parameters!") else { return expr }
        var out = expr
        let re = try! NSRegularExpression(pattern: "=?Parameters!([\\wäöüÄÖÜß]+)\\.Value")
        for m in re.matches(in: expr, range: NSRange(expr.startIndex..., in: expr)).reversed() {
            let name = String(expr[Range(m.range(at: 1), in: expr)!])
            out.replaceSubrange(Range(m.range, in: out)!, with: P[name] ?? "")
        }
        return out
    }

    static func isHidden(_ expr: String, _ P: [String: String]) -> Bool {
        guard !expr.isEmpty, !expr.contains("RowNumber"), !expr.contains("Fields!") else { return false }
        let re = try! NSRegularExpression(pattern: "Parameters!([\\wäöüÄÖÜß]+)\\.Value\\s*=\\s*\"([^\"]*)\"\\s*,\\s*(True|False)")
        if let m = re.firstMatch(in: expr, range: NSRange(expr.startIndex..., in: expr)) {
            let name = String(expr[Range(m.range(at: 1), in: expr)!])
            let val = String(expr[Range(m.range(at: 2), in: expr)!])
            let t = String(expr[Range(m.range(at: 3), in: expr)!]) == "True"
            return (P[name] ?? "") == val ? t : !t
        }
        let re2 = try! NSRegularExpression(pattern: "^=Parameters!([\\wäöüÄÖÜß]+)\\.Value$")
        if let m = re2.firstMatch(in: expr, range: NSRange(expr.startIndex..., in: expr)) {
            let name = String(expr[Range(m.range(at: 1), in: expr)!])
            return (P[name] ?? "").lowercased() == "true"
        }
        return false
    }

    // MARK: Aufbau der Seiten

    static func render(_ customer: Node, _ variant: ProtocolVariant) -> Canvas {
        guard available else { return Canvas() }
        let P = parameters(customer, variant)
        let canvas = Canvas()
        let items = variant.items
        func item(_ name: String) -> LayoutItem? { items.first { $0.name == name } }

        // Checklisten (zwei Spalten wie in der Vorlage)
        func checkRows(_ list: Checklist) -> [(String, String)] {
            list.items.map { ($0, customer.props[Checklist.key(list, $0)] ?? "") }
        }
        let besRows = checkRows(.besichtigung), erpRows = checkRows(.erprobung)
        let besRowH = ETCLayout.Tablix2_rows[0], erpRowH = ETCLayout.Tablix5_rows[0]
        // Zeilenhöhen je Spalte (lange Texte machen die Zeile höher, CanGrow)
        func heights(_ rows: [(String, String)], _ base: Double, _ w: Double) -> [Double] {
            var it = LayoutItem(kind: .text, size: 9); it.w = w
            return rows.map { max(base, neededHeight($0.0, it) + 0.06) }
        }
        let besHalf = (besRows.count + 1) / 2, erpHalf = (erpRows.count + 1) / 2
        let besL = heights(Array(besRows.prefix(besHalf)), besRowH, 6.66615), besR = heights(Array(besRows.dropFirst(besHalf)), besRowH, 6.69531)
        let erpL = heights(Array(erpRows.prefix(erpHalf)), erpRowH, 6.68318), erpR = heights(Array(erpRows.dropFirst(erpHalf)), erpRowH, 6.69531)
        let besGrow = max(0, max(besL.reduce(0, +), besR.reduce(0, +)) - besRowH)
        let erpGrow = max(0, max(erpL.reduce(0, +), erpR.reduce(0, +)) - erpRowH)
        let tableHeights: [String: [Double]] = ["Tablix2": besL, "Tablix3": besR, "Tablix4": erpL, "Tablix5": erpR]

        guard let r7 = item("rectangle7"), let r6 = item("rectangle6"), let r8 = item("rectangle8") else { return canvas }
        let r7Bottom = r7.y + r7.h, r6Bottom = r6.y + r6.h
        func shift(_ y: Double) -> Double {
            var s = 0.0
            if y >= r7Bottom - 0.001 { s += besGrow }
            if y >= r6Bottom - 0.001 { s += erpGrow }
            return s
        }
        let page1Bottom = r8.y + r8.h

        // Seite 1: alles bis einschließlich Unterschrift; danach Seitenumbruch
        // Falls der Inhalt nicht auf Seite 1 passt, rutschen Protokollierung/Unterschrift auf Seite 2
        let overflow = (page1Bottom + shift(page1Bottom)) > contentBottom
        var groupPage: [String: (page: Int, dy: Double)] = [:]
        if overflow, let r3 = item("rectangle3") {
            let dy = topStart - (r3.y + shift(r3.y))
            for g in ["rectangle3", "rectangle8", "Rectangle10"] { groupPage[g] = (1, dy) }
        }

        let restStart = page1Bottom   // Teile nach dem Seitenumbruch
        var cursorPage = overflow ? 1 : 0
        var flowY = 0.0               // verschoben für die Elemente nach dem Umbruch
        let page2Base = topStart - (item("Rectangle5")!.y)

        // Messwerttabelle vorbereiten
        let rows = measurementRows(customer, variant)
        let cols = variant.columns
        let headerItem = LayoutItem(kind: .text, size: 8, bold: true, bg: "WhiteSmoke", border: [0.25, 0.25, 0.25, 0.25],
                                    pad: [2, 2, 2, 2], vertical: true)
        let cellItem = LayoutItem(kind: .text, size: 6, border: [0.25, 0.25, 0.25, 0.25], pad: [2, 2, 2, 2])
        let headers = (1...17).map { P[String(format: "dt_01_dc_%02d_name", $0)] ?? "" }
        let headerH = max(ETCLayout.table1_rows[0], zip(headers, cols).map { h, w -> Double in
            var it = headerItem; it.w = w; it.h = 0.63; it.vertical = true
            let width = attributed(h, it).boundingRect(with: NSSize(width: 10000, height: 100), options: [.usesLineFragmentOrigin]).width
            return (ceil(width) + 6) / cm
        }.max() ?? 0.63)

        // Elemente nach Seite 1 der Reihe nach setzen
        let r5 = item("Rectangle5")!
        cursorPage += 1
        flowY = page2Base
        let tableTop = r5.y + 0.53528 + flowY
        var curPage = cursorPage
        var y = tableTop

        // Überschrift „Messwerte“
        if let t = item("textbox50") {
            let tt = t
            let pg = curPage
            canvas.add(pg) { ctx in drawText(ctx, eval(tt.value, P), tt, x: tt.x, y: tt.y + flowY, w: tt.w, h: tt.h) }
        }
        func drawHeader(page: Int, at top: Double) {
            var x = r5.x
            for (i, w) in cols.enumerated() {
                let h = headers[i], xx = x
                canvas.add(page) { ctx in drawText(ctx, h, headerItem, x: xx, y: top, w: w, h: headerH) }
                x += w
            }
        }
        drawHeader(page: curPage, at: y)
        y += headerH
        for row in rows {
            let rh = max(ETCLayout.table1_rows[1], zip(row.cells, cols).map { s, w -> Double in
                var it = cellItem; it.w = w; it.bold = row.bold
                return neededHeight(s, it)
            }.max() ?? 0.4)
            if y + rh > contentBottom {
                curPage += 1
                y = topStart
                drawHeader(page: curPage, at: y)
                y += headerH
            }
            var x = r5.x
            for (i, w) in cols.enumerated() {
                var it = cellItem; it.bold = row.bold
                let s = row.cells[i], xx = x, yy = y
                let colorName: String? = i == 16 ? (row.passed == "Nein" ? "Red" : "Green") : nil
                canvas.add(curPage) { ctx in drawText(ctx, s, it, x: xx, y: yy, w: w, h: rh, colorName: colorName) }
                x += w
            }
            y += rh
        }

        // Erdungswiderstand (Abstand zur Tabelle wie in der Vorlage)
        var after = y + ((item("textbox249")!.y) - (r5.y + r5.h))
        if after + 0.4 > contentBottom { curPage += 1; after = topStart }
        for n in ["textbox249", "textbox254"] {
            if let t = item(n) {
                let pg = curPage, yy = after
                canvas.add(pg) { ctx in drawText(ctx, eval(t.value, P), t, x: t.x, y: yy, w: t.w, h: t.h) }
            }
        }
        after += 0.4

        // Dokumentationstexte (Meldungen des Geräts)
        if P["dokumentationstexte_hidden"] != "True", let r14 = item("Rectangle14"), let t49 = item("textbox49") {
            var top = after + (r14.y - (item("textbox249")!.y + 0.4))
            if top + 1.2 > contentBottom { curPage += 1; top = topStart }
            let pg0 = curPage, titleY = top + (t49.y - r14.y)
            canvas.add(pg0) { ctx in drawText(ctx, eval(t49.value, P), t49, x: t49.x, y: titleY, w: t49.w, h: t49.h) }
            let dcols = ETCLayout.table2
            let dx0 = r14.x + 0.49742
            var dy = top + 0.64111
            let dhead = (18...22).map { P[String(format: "dt_01_dc_%02d_name", $0)] ?? "" }
            var dh = headerItem; dh.vertical = false; dh.valign = "Bottom"
            func dHeader(_ page: Int, _ top: Double) {
                var x = dx0
                for (i, w) in dcols.enumerated() {
                    let s = dhead[i], xx = x
                    canvas.add(page) { ctx in drawText(ctx, s, dh, x: xx, y: top, w: w, h: ETCLayout.table2_rows[0]) }
                    x += w
                }
            }
            var pg = curPage
            dHeader(pg, dy); dy += ETCLayout.table2_rows[0]
            var nr = 0
            for n in customer.allNodes {
                for r in DeviceData.reports(n) {
                    nr += 1
                    let bew = r.passed == true ? "bestanden" : (r.passed == false ? "nicht bestanden" : "")
                    let cells = ["\(nr)", n.name, r.text, r.type, bew]
                    let rh = max(ETCLayout.table2_rows[1], zip(cells, dcols).map { s, w -> Double in
                        var it = cellItem; it.w = w; return neededHeight(s, it)
                    }.max() ?? 0.4)
                    if dy + rh > contentBottom { pg += 1; dy = topStart; dHeader(pg, dy); dy += ETCLayout.table2_rows[0] }
                    var x = dx0
                    for (i, w) in dcols.enumerated() {
                        let s = cells[i], xx = x, yy = dy
                        canvas.add(pg) { ctx in drawText(ctx, s, cellItem, x: xx, y: yy, w: w, h: rh) }
                        x += w
                    }
                    dy += rh
                }
            }
            curPage = pg
            after = dy
        }

        // Bemerkungen mit Bild (je Bemerkung ein Block: Überschrift, Text, Bild)
        let remarks = Remarks.list(customer)
        if P["bemerkungstexte_hidden"] != "True", let t65 = items.first(where: { $0.name == "textbox65" }) {
            var top = after + 0.5
            var pg = curPage
            // Überschrift „Bemerkungen“ zusammen mit der ersten Bemerkung halten
            let firstH = remarks.first.map { 1.3 + (Remarks.imageURL($0) == nil ? 0 : 9.33) } ?? 0.7
            if top + 0.5 + firstH > contentBottom { pg += 1; top = topStart }
            let tt = t65, ty = top
            canvas.add(pg) { ctx in drawText(ctx, eval(tt.value, P), tt, x: tt.x, y: ty, w: tt.w, h: tt.h) }
            var y = top + tt.h
            var head = LayoutItem(kind: .text, size: 10, bold: true, pad: [2, 2, 2, 2])
            head.w = 19.7
            var body = LayoutItem(kind: .text, size: 9, pad: [2, 2, 2, 2])
            body.w = 19.7
            for r in remarks {
                let img = Remarks.imageURL(r).flatMap { NSImage(contentsOf: $0) }
                let hT = max(0.63, neededHeight(r.title, head)), hB = r.text.isEmpty ? 0 : max(0.63, neededHeight(r.text, body))
                let hI = img == nil ? 0.0 : 9.17854 + 0.15
                if y + hT + hB + hI > contentBottom { pg += 1; y = topStart }
                let yy = y, x0 = tt.x
                canvas.add(pg) { ctx in
                    drawText(ctx, r.title, head, x: x0, y: yy, w: 19.7, h: hT)
                    if hB > 0 { drawText(ctx, r.text, body, x: x0, y: yy + hT, w: 19.7, h: hB) }
                    if let img {
                        NSGraphicsContext.saveGraphicsState()
                        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
                        let box = CGRect(x: x0 * cm, y: (yy + hT + hB + 0.15) * cm, width: 19.7 * cm, height: 9.17854 * cm)
                        let s = min(box.width / img.size.width, box.height / img.size.height)
                        let rr = CGRect(x: box.minX, y: box.minY, width: img.size.width * s, height: img.size.height * s)
                        img.draw(in: rr, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
                        NSGraphicsContext.restoreGraphicsState()
                    }
                }
                y += hT + hB + hI + 0.3
            }
            curPage = pg
        }

        // Feste Elemente von Seite 1 (und ggf. verschobene Gruppen)
        let flowGroups: Set<String> = ["Rectangle5", "Rectangle14", "rectangle9", "textbox249", "textbox254", "FOOTER"]
        for it in items where !flowGroups.contains(it.group) && it.y < restStart + 0.001 {
            if isHidden(it.hidden, P) { continue }
            let gp = groupPage[it.group]
            let page = gp?.page ?? 0
            let yy = it.y + shift(it.y) + (gp?.dy ?? 0)
            var hh = it.h
            if it.name == "rectangle7" { hh += besGrow }
            if it.name == "rectangle6" { hh += erpGrow }
            let t = it
            switch it.kind {
            case .text:
                let s = eval(it.value, P)
                canvas.add(page) { ctx in drawText(ctx, s, t, x: t.x, y: yy, w: t.w, h: hh) }
            case .rect:
                canvas.add(page) { ctx in
                    let r = CGRect(x: t.x * cm, y: yy * cm, width: t.w * cm, height: hh * cm)
                    if !t.bg.isEmpty { ctx.setFillColor(color(t.bg).cgColor); ctx.fill(r) }
                    drawBorder(ctx, r, t.border, t.borderColor)
                }
            case .line:
                canvas.add(page) { ctx in
                    ctx.setStrokeColor(color(t.borderColor[0]).cgColor)
                    ctx.setLineWidth(max(t.border[0], 0.5))
                    ctx.move(to: CGPoint(x: t.x * cm, y: yy * cm)); ctx.addLine(to: CGPoint(x: (t.x + t.w) * cm, y: yy * cm))
                    ctx.strokePath()
                }
            case .image:
                if t.name == "image1", let img = logoImage() {
                    canvas.add(page) { ctx in
                        NSGraphicsContext.saveGraphicsState()
                        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
                        let box = CGRect(x: t.x * cm, y: yy * cm, width: t.w * cm, height: hh * cm)
                        let s = min(box.width / img.size.width, box.height / img.size.height)
                        let r = CGRect(x: box.minX, y: box.minY, width: img.size.width * s, height: img.size.height * s)
                        img.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
                        NSGraphicsContext.restoreGraphicsState()
                    }
                }
            case .table:
                let (rowsData, rowH, boxA, boxB, textX, textW): ([(String, String)], Double, Double, Double, Double, Double) = {
                    let half = (besRows.count + 1) / 2, halfE = (erpRows.count + 1) / 2
                    switch t.name {
                    case "Tablix2": return (Array(besRows.prefix(half)), besRowH, 0.5, 1.7, 2.80604, 6.66615)
                    case "Tablix3": return (Array(besRows.dropFirst(half)), ETCLayout.Tablix3_rows[0], 0.5, 1.8, 2.90469, 6.69531)
                    case "Tablix4": return (Array(erpRows.prefix(halfE)), ETCLayout.Tablix4_rows[0], 0.5, 1.68297, 2.78901, 6.68318)
                    default: return (Array(erpRows.dropFirst(halfE)), erpRowH, 0.5, 1.78297, 2.88766, 6.69531)
                    }
                }()
                var box = LayoutItem(kind: .text, size: 7, family: "Arial Black", align: "Center", valign: "Middle",
                                     border: [0.75, 0.75, 0.75, 0.75], pad: [0, 0, 0, 1])
                box.w = 0.3; box.h = 0.33528
                var txt = LayoutItem(kind: .text, size: 9)
                txt.w = textW; txt.h = 0.4
                let hs = tableHeights[t.name] ?? []
                _ = rowH
                for (i, r) in rowsData.enumerated() {
                    let ry = yy + hs.prefix(i).reduce(0, +)
                    let ok = r.1 == "i.O." ? "X" : "", nok = r.1 == "n.i.O." ? "X" : ""
                    let label = r.0
                    let th = (i < hs.count ? hs[i] : 0.45) - 0.05
                    canvas.add(page) { ctx in
                        drawText(ctx, ok, box, x: t.x + boxA, y: ry + 0.1, w: 0.3, h: 0.33528)
                        drawText(ctx, nok, box, x: t.x + boxB, y: ry + 0.1, w: 0.3, h: 0.33528)
                        drawText(ctx, label, txt, x: t.x + textX, y: ry + 0.05, w: textW, h: th)
                    }
                }
            }
        }
        _ = curPage
        return canvas
    }

    /// Logo oben links: eigenes Logo aus den Einstellungen
    static func logoImage() -> NSImage? {
        guard let p = UserDefaults.standard.string(forKey: "an.logo"), !p.isEmpty else { return nil }
        return NSImage(contentsOfFile: p)
    }

    /// PDF schreiben
    static func writePDF(_ customer: Node, to url: URL, variant: ProtocolVariant? = nil) -> Bool {
        let variant = variant ?? ProtocolVariant(stored: customer.props["protokollvorlage"] ?? "")
        guard available else { return false }
        let canvas = render(customer, variant)
        var box = CGRect(x: 0, y: 0, width: pageW * cm, height: pageH * cm)
        guard let ctx = CGContext(url as CFURL, mediaBox: &box, [kCGPDFContextTitle as String: "Prüfprotokoll \(customer.name)"] as CFDictionary)
        else { return false }
        drawPages(customer, variant: variant, canvas: canvas, into: ctx)
        ctx.closePDF()
        return true
    }

    /// Seiten des Protokolls in einen offenen PDF-Kontext zeichnen (ab Seite `from`, z. B. nur die Messwerte)
    static func drawPages(_ customer: Node, variant: ProtocolVariant, canvas: Canvas? = nil, into ctx: CGContext, from: Int = 0) {
        let canvas = canvas ?? render(customer, variant)
        let box = CGRect(x: 0, y: 0, width: pageW * cm, height: pageH * cm)
        let P = parameters(customer, variant)
        let footer = variant.items.filter { $0.group == "FOOTER" }
        let total = canvas.pages.count
        for (i, ops) in canvas.pages.enumerated() where i >= from {
            ctx.beginPDFPage(nil)
            ctx.saveGState()
            ctx.translateBy(x: 0, y: box.height)
            ctx.scaleBy(x: 1, y: -1)
            for op in ops { op(ctx) }
            // Fußzeile
            let fy = pageH - footerH
            for f in footer {
                switch f.kind {
                case .line:
                    ctx.setStrokeColor(color(f.borderColor[0]).cgColor); ctx.setLineWidth(max(f.border[0], 0.5))
                    ctx.move(to: CGPoint(x: f.x * cm, y: (fy + f.y) * cm)); ctx.addLine(to: CGPoint(x: (f.x + f.w) * cm, y: (fy + f.y) * cm))
                    ctx.strokePath()
                case .text:
                    drawText(ctx, eval(f.value, P, page: i + 1, total: total), f, x: f.x, y: fy + f.y, w: f.w, h: f.h)
                default: break
                }
            }
            ctx.restoreGState()
            ctx.endPDFPage()
        }
    }
}
