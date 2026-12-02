import AppKit

/// Variante des Protokolls: mit oder ohne Betriebsmittel in der Messwerttabelle
enum ProtocolVariant: String, CaseIterable, Identifiable {
    case betriebsmittel = "VDE 0100 mit Betriebsmitteln"
    case stromkreis = "VDE 0100 nur Stromkreise"
    var id: String { rawValue }

    /// Auch ältere gespeicherte Bezeichnungen erkennen
    init(stored: String) {
        let s = stored.lowercased()
        self = s.contains("stromkreis") ? .stromkreis : .betriebsmittel
    }
}

/// Prüfprotokoll nach DIN VDE 0100-600 als PDF (A4 hoch, eigenes Layout)
@MainActor
enum ProtocolReport {
    static let cm: CGFloat = 72.0 / 2.54
    static let pageW = 21.0, pageH = 29.7
    static let left = 1.5, right = 19.5
    static var width: Double { right - left }
    static let top = 1.2
    static let bottom = 29.7 - 1.5           // Platz für die Fußzeile
    static let accent = NSColor(calibratedRed: 0.11, green: 0.30, blue: 0.62, alpha: 1)
    static let shade = NSColor(calibratedWhite: 0.94, alpha: 1)
    static let rule = NSColor(calibratedWhite: 0.70, alpha: 1)
    static let green = NSColor(calibratedRed: 0, green: 0.5, blue: 0.15, alpha: 1)
    static let red = NSColor(calibratedRed: 0.8, green: 0.1, blue: 0.1, alpha: 1)

    // MARK: Zeichnen (Koordinaten in cm, Ursprung oben links)

    final class Canvas {
        var pages: [[(CGContext) -> Void]] = [[]]
        func add(_ page: Int, _ op: @escaping (CGContext) -> Void) {
            while pages.count <= page { pages.append([]) }
            pages[page].append(op)
        }
    }

    struct Style {
        var size = 9.0
        var bold = false
        var color = NSColor.black
        var align = NSTextAlignment.left
        var vertical = false
        var pad = 2.0                          // pt
    }

    static func font(_ st: Style) -> NSFont {
        NSFont(name: st.bold ? "HelveticaNeue-Bold" : "HelveticaNeue", size: st.size)
            ?? (st.bold ? .boldSystemFont(ofSize: st.size) : .systemFont(ofSize: st.size))
    }

    static func attributed(_ s: String, _ st: Style) -> NSAttributedString {
        let ps = NSMutableParagraphStyle()
        ps.alignment = st.align
        ps.lineBreakMode = .byWordWrapping
        return NSAttributedString(string: s, attributes: [.font: font(st), .foregroundColor: st.color, .paragraphStyle: ps])
    }

    /// Höhe in cm, die ein Text bei gegebener Breite braucht
    static func height(_ s: String, _ st: Style, width w: Double) -> Double {
        guard !s.isEmpty else { return 0 }
        let r = attributed(s, st).boundingRect(with: NSSize(width: max(w * cm - 2 * st.pad, 1), height: 10000),
                                              options: [.usesLineFragmentOrigin, .usesFontLeading])
        return (ceil(r.height) + 2 * st.pad) / cm
    }

    static func text(_ ctx: CGContext, _ s: String, _ st: Style, x: Double, y: Double, w: Double, h: Double) {
        guard !s.isEmpty else { return }
        let a = attributed(s, st)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
        let r = CGRect(x: x * cm, y: y * cm, width: w * cm, height: h * cm)
        if st.vertical {
            ctx.saveGState()
            ctx.translateBy(x: r.minX, y: r.maxY)
            ctx.rotate(by: -.pi / 2)
            let tr = a.boundingRect(with: NSSize(width: r.height - 2 * st.pad, height: 1000), options: [.usesLineFragmentOrigin])
            a.draw(with: CGRect(x: st.pad, y: max(st.pad, (r.width - ceil(tr.height)) / 2), width: r.height - 2 * st.pad, height: r.width),
                   options: [.usesLineFragmentOrigin])
            ctx.restoreGState()
        } else {
            let inner = r.insetBy(dx: st.pad, dy: st.pad)
            let tr = a.boundingRect(with: NSSize(width: inner.width, height: 10000), options: [.usesLineFragmentOrigin, .usesFontLeading])
            let y0 = inner.minY + max(0, (inner.height - tr.height) / 2)
            a.draw(with: CGRect(x: inner.minX, y: y0, width: inner.width, height: max(inner.height, tr.height)),
                   options: [.usesLineFragmentOrigin, .usesFontLeading])
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    static func box(_ ctx: CGContext, x: Double, y: Double, w: Double, h: Double, fill: NSColor? = nil, stroke: NSColor? = nil, line: CGFloat = 0.5) {
        let r = CGRect(x: x * cm, y: y * cm, width: w * cm, height: h * cm)
        if let fill { ctx.setFillColor(fill.cgColor); ctx.fill(r) }
        if let stroke { ctx.setStrokeColor(stroke.cgColor); ctx.setLineWidth(line); ctx.stroke(r) }
    }

    static func hline(_ ctx: CGContext, x: Double, y: Double, w: Double, color: NSColor = rule, line: CGFloat = 0.5) {
        ctx.setStrokeColor(color.cgColor); ctx.setLineWidth(line)
        ctx.move(to: CGPoint(x: x * cm, y: y * cm)); ctx.addLine(to: CGPoint(x: (x + w) * cm, y: y * cm)); ctx.strokePath()
    }

    static func image(_ ctx: CGContext, _ img: NSImage, x: Double, y: Double, w: Double, h: Double, alignRight: Bool = false) {
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
        let b = CGRect(x: x * cm, y: y * cm, width: w * cm, height: h * cm)
        let s = min(b.width / max(img.size.width, 1), b.height / max(img.size.height, 1))
        let iw = img.size.width * s, ih = img.size.height * s
        let r = CGRect(x: alignRight ? b.maxX - iw : b.minX, y: b.minY, width: iw, height: ih)
        img.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        NSGraphicsContext.restoreGraphicsState()
    }

    /// Logo: nur das eigene Logo aus den Einstellungen (die App bringt kein Logo mit)
    static func logoImage() -> NSImage? {
        let d = UserDefaults.standard
        if let p = d.string(forKey: "an.logo"), !p.isEmpty, let img = NSImage(contentsOfFile: p) { return img }
        return nil
    }

    // MARK: Fließender Aufbau

    /// Schreibt Elemente untereinander und beginnt bei Bedarf eine neue Seite
    final class Flow {
        let canvas = Canvas()
        var page = 0
        var y = ProtocolReport.top
        func need(_ h: Double) { if y + h > ProtocolReport.bottom { newPage() } }
        func newPage() { page += 1; y = ProtocolReport.top }
        func draw(_ op: @escaping (CGContext) -> Void) { canvas.add(page, op) }
    }

    static let label = Style(size: 8, color: NSColor(calibratedWhite: 0.35, alpha: 1))
    static let value = Style(size: 9)

    static func sectionTitle(_ f: Flow, _ title: String, keepWith: Double = 1.2) {
        f.need(0.75 + keepWith)
        let y = f.y + 0.15
        f.draw { ctx in
            box(ctx, x: left, y: y, w: width, h: 0.55, fill: shade)
            box(ctx, x: left, y: y, w: 0.12, h: 0.55, fill: accent)
            text(ctx, title, Style(size: 10, bold: true, color: accent), x: left + 0.2, y: y, w: width - 0.2, h: 0.55)
        }
        f.y += 0.8
    }

    /// Zwei Spalten mit Bezeichnung/Wert-Paaren
    static func fields(_ f: Flow, _ pairs: [(String, String)], columns: Int = 2, labelW: Double = 3.4) {
        let colW = width / Double(columns)
        let rowsN = (pairs.count + columns - 1) / columns
        for r in 0..<rowsN {
            let cells = (0..<columns).compactMap { c -> (Int, String, String)? in
                let i = r + c * rowsN
                return i < pairs.count ? (c, pairs[i].0, pairs[i].1) : nil
            }
            let h = max(0.44, cells.map { height($0.2, value, width: colW - labelW - 0.2) }.max() ?? 0.44)
            f.need(h)
            let y = f.y
            f.draw { ctx in
                for (c, l, v) in cells {
                    let x = left + Double(c) * colW
                    text(ctx, l, label, x: x, y: y, w: labelW, h: h)
                    text(ctx, v, value, x: x + labelW, y: y, w: colW - labelW - 0.2, h: h)
                    hline(ctx, x: x + labelW, y: y + h - 0.05, w: colW - labelW - 0.3, color: NSColor(calibratedWhite: 0.85, alpha: 1), line: 0.4)
                }
            }
            f.y += h
        }
        f.y += 0.15
    }

    /// Prüfpunkte mit Ergebnis (zweispaltig)
    static func checklist(_ f: Flow, _ customer: Node, _ list: Checklist) {
        let rows = list.items.map { ($0, customer.props[Checklist.key(list, $0)] ?? "") }
        let colW = width / 2, markW = 1.4
        let half = (rows.count + 1) / 2
        for r in 0..<half {
            let cells = [r, r + half].filter { $0 < rows.count }.enumerated().map { ($0.offset, rows[$0.element]) }
            let h = max(0.4, cells.map { height($0.1.0, value, width: colW - markW - 0.2) }.max() ?? 0.4)
            f.need(h)
            let y = f.y
            f.draw { ctx in
                for (c, row) in cells {
                    let x = left + Double(c) * colW
                    let v = row.1
                    let col: NSColor = (v == "n.i.O." || v == "nein") ? red : ((v == "i.O." || v == "ja") ? green : .gray)
                    box(ctx, x: x + 0.05, y: y + 0.05, w: markW - 0.2, h: h - 0.1, stroke: rule, line: 0.4)
                    text(ctx, v.isEmpty ? "–" : v, Style(size: 8, bold: true, color: col, align: .center, pad: 1),
                         x: x + 0.05, y: y + 0.05, w: markW - 0.2, h: h - 0.1)
                    text(ctx, row.0, value, x: x + markW, y: y, w: colW - markW - 0.2, h: h)
                }
            }
            f.y += h
        }
        f.y += 0.15
    }

    /// Messwert aus dem Gerätewert lesbar darstellen: "516E-03" Ohm → "516 mOhm"
    static func deviceValue(_ raw: String, _ unit: String) -> String {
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
            [a.map { deviceValue($0.raw, $0.unit) }, b.map { deviceValue($0.raw, $0.unit) }].compactMap { $0 }.joined(separator: " / ")
        }
        func manual(_ v: String?, _ unit: String) -> String { (v ?? "").isEmpty ? "" : "\(v!) \(unit)" }
        func passText(_ n: Node) -> String {
            // Bewertung des Prüfgeräts; ohne Gerätemessung die eigene Bewertung
            let ms = DeviceData.measurements(n)
            if !ms.isEmpty { return ms.contains { $0.passed == false } ? "Nein" : "Ja" }
            switch Eval.status(of: n) { case .ok: return "Ja"; case .fail: return "Nein"; case .open: return "" }
        }
        func circuitRow(_ n: Node) -> Row {
            let p = n.props
            var zs = pair(worst(n, { $0 == "ZLPE" }, "ZLPE", max: true), worst(n, { $0 == "ZLPE" }, "IK", max: false))
            if zs.isEmpty { zs = [manual(p["zs"], "Ohm"), manual(p["ik"], "A")].filter { !$0.isEmpty }.joined(separator: " / ") }
            var zi = pair(worst(n, { $0.hasPrefix("ZLN") }, "ZLN", max: true), worst(n, { $0.hasPrefix("ZLN") }, "IK", max: false))
            if zi.isEmpty { zi = [manual(p["zln"], "Ohm"), manual(p["ikln"], "A")].filter { !$0.isEmpty }.joined(separator: " / ") }
            let riso = worst(n, { $0 == "RISO" }, "RISO", max: false).map { deviceValue($0.raw, $0.unit) } ?? manual(p["riso"], "MOhm")
            let rlo = worst(n, { $0 == "RLO" }, "RLO", max: true).map { deviceValue($0.raw, $0.unit) } ?? manual(p["rlo"], "Ohm")
            var q = (p["querschnitt"] ?? "").replacingOccurrences(of: ",", with: ".")
            if let pe = p["pe"], !pe.isEmpty { q += " / PE " + pe.replacingOccurrences(of: ",", with: ".") }
            return Row(cells: [p["nr"] ?? "", n.name, p["leitung"] ?? "", p["adern"] ?? "", q, p["char"] ?? "",
                               (p["inenn"] ?? "").isEmpty ? "" : (p["inenn"]! + "A"), zs, zi, riso, "", "", "", "", "", rlo, passText(n)],
                       bold: false, passed: passText(n))
        }
        func rcdRow(_ n: Node) -> Row {
            let p = n.props
            let id = worst(n, { $0.hasPrefix("IF") }, "ID", max: true).map { deviceValue($0.raw, $0.unit) } ?? manual(p["ia"], "mA")
            let ta = worst(n, { $0 == "IDN-ta" }, "ta", max: true).map { deviceValue($0.raw, $0.unit) } ?? manual(p["ta"], "ms")
            let ub = worst(n, { $0.hasSuffix("UIDN") }, "UIDN", max: true).map { deviceValue($0.raw, $0.unit) } ?? manual(p["ul"], "V")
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


    // MARK: Aufbau

    static func render(_ c: Node, _ variant: ProtocolVariant) -> Canvas {
        let f = Flow()
        let p = c.props, d = UserDefaults.standard
        func s(_ k: String) -> String { p[k] ?? "" }
        func ds(_ k: String) -> String { d.string(forKey: k) ?? "" }

        // Kopf: Logo links, Titel rechts
        let logo = logoImage()
        let protNr = s("protokollnr")
        f.draw { ctx in
            if let logo { image(ctx, logo, x: left, y: top, w: 5, h: 2) }
            let tx = logo == nil ? left : left + 5.5, tw = right - tx
            text(ctx, "Prüfprotokoll", Style(size: 20, bold: true, color: accent, align: logo == nil ? .left : .right, pad: 0),
                 x: tx, y: top, w: tw, h: 0.9)
            text(ctx, "Prüfung elektrischer Anlagen nach DIN VDE 0100-600 / DIN VDE 0105-100",
                 Style(size: 9, color: .darkGray, align: logo == nil ? .left : .right, pad: 0), x: tx, y: top + 0.95, w: tw, h: 0.5)
            if !protNr.isEmpty {
                text(ctx, "Protokoll-Nr. " + protNr, Style(size: 9, bold: true, align: logo == nil ? .left : .right, pad: 0),
                     x: tx, y: top + 1.45, w: tw, h: 0.5)
            }
            hline(ctx, x: left, y: top + 2.2, w: width, color: accent, line: 1.2)
        }
        f.y = top + 2.3

        // Auftraggeber / Auftragnehmer
        sectionTitle(f, "Auftraggeber und Auftragnehmer")
        let kundenNr = p["etc.id"].flatMap { $0.isEmpty ? nil : $0 } ?? (Int(s("ident")).map { String(format: "%07d", $0) } ?? "")
        fields(f, [("Auftraggeber", c.name), ("Anschrift", s("adresse")),
                   ("PLZ Ort", [s("plz"), s("ort")].filter { !$0.isEmpty }.joined(separator: " ")),
                   ("Ansprechpartner", s("ansprechpartner")), ("Kunden-Nr.", kundenNr), ("Auftrags-Nr.", s("auftrag")),
                   ("Auftragnehmer", ds("an.firma")), ("Anschrift", ds("an.anschrift")), ("PLZ Ort", ds("an.plzort")),
                   ("Telefon", ds("an.telefon")), ("Prüfer", s("pruefer")), ("", "")])

        // Anlage
        sectionTitle(f, "Anlage")
        let netz = [s("spannung").isEmpty ? "" : s("spannung") + " V", (s("frequenz").isEmpty ? "50" : s("frequenz")) + " Hz"]
            .filter { !$0.isEmpty }.joined(separator: " / ")
        fields(f, [("Anlage", s("anlage")), ("Zählernummer", s("zaehlernr")), ("Zählerstand (kWh)", s("zaehlerstand")),
                   ("Netz", netz), ("Netzform", s("netz")), ("Netzbetreiber", s("evu"))])

        // Prüfung
        sectionTitle(f, "Prüfung")
        let beginn = s("beginn").isEmpty ? s("datum") : s("beginn"), ende = s("ende").isEmpty ? s("datum") : s("ende")
        fields(f, [("Grund der Prüfung", s("pruefgrund")), ("Durchgeführt nach", s("norm")),
                   ("Beginn", beginn), ("Ende", ende),
                   ("Messgeräte (EN 61557)", s("messgeraet")), ("", "")])

        sectionTitle(f, "Besichtigung"); checklist(f, c, .besichtigung)
        sectionTitle(f, "Erprobung"); checklist(f, c, .erprobung)
        sectionTitle(f, "Protokollierung"); checklist(f, c, .protokollierung)

        // Ergebnis und Unterschrift
        sectionTitle(f, "Nächste Prüfung und Unterschrift", keepWith: 3.5)
        fields(f, [("Nächste Prüfung", s("naechste")), ("Prüfzyklus (Monate)", s("zyklus")),
                   ("Mängel beheben bis", s("instandsetzung")), ("Bemerkung", s("bemerkung"))])
        f.need(2.2)
        let sy = f.y + 1.2
        let ort = [s("protokollort"), ende].filter { !$0.isEmpty }.joined(separator: ", ")
        f.draw { ctx in
            let w = width / 2 - 0.5
            for (i, l) in ["Ort, Datum, Unterschrift Prüfer", "Unterschrift Auftraggeber"].enumerated() {
                let x = left + Double(i) * (w + 1)
                if i == 0 { text(ctx, ort, value, x: x, y: sy - 0.6, w: w, h: 0.5) }
                hline(ctx, x: x, y: sy, w: w, color: .black, line: 0.6)
                text(ctx, l, label, x: x, y: sy + 0.05, w: w, h: 0.45)
            }
        }
        f.y = sy + 0.7

        // Messwerte
        f.y += 0.3
        sectionTitle(f, "Messwerte", keepWith: 3.5)
        let rows = measurementRows(c, variant)
        let headers = ["Nr.", "Stromkreis / Objekt", "Leitung", "Adern", "mm²", "Char.", "In", "Zs / Ik L-PE", "Zi / Ik L-N",
                       "RISO", "RCD In", "IΔN", "IΔ", "tA", "UΔ", "RLO", "i.O."]
        let raw = [0.7, 2.9, 1.3, 0.6, 1.1, 0.8, 0.9, 1.7, 1.6, 1.6, 0.9, 0.9, 1.0, 1.0, 0.9, 1.4, 0.7]
        let scale = width / raw.reduce(0, +)
        let cols = raw.map { $0 * scale }
        let head = Style(size: 7, bold: true, vertical: true, pad: 1.5)
        let cell = Style(size: 6.5, pad: 1.5)
        let headH = max(0.8, (headers.map { attributed($0, head).size().width }.max() ?? 30) / cm + 0.15)
        func drawHeader() {
            let y = f.y
            f.draw { ctx in
                var x = left
                for (i, w) in cols.enumerated() {
                    box(ctx, x: x, y: y, w: w, h: headH, fill: shade, stroke: rule, line: 0.4)
                    text(ctx, headers[i], head, x: x, y: y, w: w, h: headH)
                    x += w
                }
            }
            f.y += headH
        }
        f.need(headH + 0.5)
        drawHeader()
        if rows.isEmpty {
            f.draw { [y = f.y] ctx in text(ctx, "Keine Messwerte erfasst.", label, x: left, y: y, w: width, h: 0.5) }
            f.y += 0.5
        }
        for row in rows {
            var st = cell; st.bold = row.bold
            let h = max(0.42, zip(row.cells, cols).map { height($0, st, width: $1) }.max() ?? 0.42)
            if f.y + h > bottom { f.newPage(); drawHeader() }
            let y = f.y
            f.draw { ctx in
                var x = left
                if row.bold { box(ctx, x: left, y: y, w: width, h: h, fill: NSColor(calibratedWhite: 0.975, alpha: 1)) }
                for (i, w) in cols.enumerated() {
                    box(ctx, x: x, y: y, w: w, h: h, stroke: rule, line: 0.3)
                    var cs = st
                    if i == cols.count - 1 {
                        cs.bold = true; cs.align = .center
                        cs.color = row.passed == "Nein" ? red : green
                    }
                    text(ctx, row.cells[i], cs, x: x, y: y, w: w, h: h)
                    x += w
                }
            }
            f.y += h
        }
        f.y += 0.3

        // Erdungswiderstand: schlechtester Wert
        let re = c.allNodes.flatMap { DeviceData.measurements($0) }.filter { $0.type == "RE" }
            .flatMap { $0.results.filter { $0.variable == "RE" && $0.value != nil } }.max { $0.value! < $1.value! }
        let reText = re.map { deviceValue($0.raw, $0.unit) }
            ?? c.allNodes.compactMap { $0.props["re"].flatMap { $0.isEmpty ? nil : "\($0) Ohm" } }.first ?? ""
        if !reText.isEmpty {
            f.need(0.5)
            let y = f.y
            f.draw { ctx in
                text(ctx, "Erdungswiderstand RE:", Style(size: 9, bold: true), x: left, y: y, w: 4.5, h: 0.5)
                text(ctx, reText, value, x: left + 4.5, y: y, w: 6, h: 0.5)
            }
            f.y += 0.6
        }

        // Meldungen des Prüfgeräts
        let reports = c.allNodes.flatMap { n in DeviceData.reports(n).map { (n, $0) } }
        if !reports.isEmpty {
            sectionTitle(f, "Dokumentationstexte des Prüfgeräts")
            let dw = [0.8, 4.2, 9.0, 2.0, 2.0].map { $0 * width / 18.0 }
            let dh = ["Nr.", "Objekt", "Text", "Art", "Bewertung"]
            var hs = Style(size: 7.5, bold: true); hs.pad = 2
            func dHeader() {
                let y = f.y
                f.draw { ctx in
                    var x = left
                    for (i, w) in dw.enumerated() {
                        box(ctx, x: x, y: y, w: w, h: 0.5, fill: shade, stroke: rule, line: 0.3)
                        text(ctx, dh[i], hs, x: x, y: y, w: w, h: 0.5); x += w
                    }
                }
                f.y += 0.5
            }
            dHeader()
            for (i, (n, r)) in reports.enumerated() {
                let bew = r.passed == true ? "bestanden" : (r.passed == false ? "nicht bestanden" : "")
                let cells = ["\(i + 1)", n.name, r.text, r.type, bew]
                let h = max(0.42, zip(cells, dw).map { height($0, cell, width: $1) }.max() ?? 0.42)
                if f.y + h > bottom { f.newPage(); dHeader() }
                let y = f.y
                f.draw { ctx in
                    var x = left
                    for (j, w) in dw.enumerated() {
                        box(ctx, x: x, y: y, w: w, h: h, stroke: rule, line: 0.3)
                        text(ctx, cells[j], cell, x: x, y: y, w: w, h: h); x += w
                    }
                }
                f.y += h
            }
            f.y += 0.3
        }

        // Bemerkungen mit Bild
        let remarks = Remarks.list(c)
        if !remarks.isEmpty {
            sectionTitle(f, "Bemerkungen", keepWith: 2)
            for r in remarks {
                let img = Remarks.imageURL(r).flatMap { NSImage(contentsOf: $0) }
                let tSt = Style(size: 10, bold: true)
                let hT = max(0.55, height(r.title, tSt, width: width)), hB = height(r.text, value, width: width)
                let hI = img == nil ? 0.0 : 9.0
                f.need(hT + hB + hI + 0.2)
                let y = f.y
                f.draw { ctx in
                    text(ctx, r.title, tSt, x: left, y: y, w: width, h: hT)
                    if hB > 0 { text(ctx, r.text, value, x: left, y: y + hT, w: width, h: hB) }
                    if let img { image(ctx, img, x: left, y: y + hT + hB + 0.1, w: width, h: 8.8) }
                }
                f.y += hT + hB + hI + 0.4
            }
        }
        return f.canvas
    }

    /// PDF schreiben
    static func writePDF(_ customer: Node, to url: URL, variant: ProtocolVariant? = nil) -> Bool {
        let variant = variant ?? ProtocolVariant(stored: customer.props["protokollvorlage"] ?? "")
        let canvas = render(customer, variant)
        var mb = CGRect(x: 0, y: 0, width: pageW * cm, height: pageH * cm)
        guard let ctx = CGContext(url as CFURL, mediaBox: &mb, [kCGPDFContextTitle as String: "Prüfprotokoll \(customer.name)"] as CFDictionary)
        else { return false }
        let total = canvas.pages.count
        let nr = customer.props["protokollnr"] ?? ""
        let foot = ["Prüfprotokoll " + customer.name, nr.isEmpty ? "" : "Nr. " + nr].filter { !$0.isEmpty }.joined(separator: " · ")
        let small = Style(size: 7.5, color: .darkGray, pad: 0)
        for (i, ops) in canvas.pages.enumerated() {
            ctx.beginPDFPage(nil)
            ctx.saveGState()
            ctx.translateBy(x: 0, y: mb.height)
            ctx.scaleBy(x: 1, y: -1)
            for op in ops { op(ctx) }
            let fy = pageH - 1.2
            hline(ctx, x: left, y: fy, w: width, color: rule, line: 0.5)
            text(ctx, foot, small, x: left, y: fy + 0.15, w: width - 3, h: 0.4)
            var r = small; r.align = .right
            text(ctx, "Seite \(i + 1) von \(total)", r, x: right - 3, y: fy + 0.15, w: 3, h: 0.4)
            ctx.restoreGState()
            ctx.endPDFPage()
        }
        ctx.closePDF()
        return true
    }
}
