import AppKit

// Modernes Layout für „Verteiler Prüfung“ (gleicher Inhalt und Aufbau wie das klassische)
@MainActor
enum VPModern {
    typealias R = VPReport
    typealias Op = (CGContext) -> Void
    static let W = R.pageW, H = R.pageH
    static let L: CGFloat = 50, top: CGFloat = 122, bot: CGFloat = 58
    static var CW: CGFloat { W - 2 * L }

    static let ink = NSColor(calibratedRed: 0.12, green: 0.14, blue: 0.17, alpha: 1)
    static let muted = NSColor(calibratedRed: 0.42, green: 0.45, blue: 0.5, alpha: 1)
    static let accent = NSColor(calibratedRed: 0.97, green: 0.77, blue: 0.0, alpha: 1)
    static let soft = NSColor(calibratedRed: 0.962, green: 0.966, blue: 0.973, alpha: 1)
    static let line = NSColor(calibratedRed: 0.87, green: 0.88, blue: 0.9, alpha: 1)
    static let green = NSColor(calibratedRed: 0.13, green: 0.58, blue: 0.32, alpha: 1)
    static let red = NSColor(calibratedRed: 0.83, green: 0.18, blue: 0.16, alpha: 1)
    static let grey = NSColor(calibratedRed: 0.5, green: 0.53, blue: 0.58, alpha: 1)

    final class Doc {
        var pages: [[Op]] = [[]]
        var y: CGFloat = VPModern.top
        func newPage() { pages.append([]); y = VPModern.top }
        func ensure(_ h: CGFloat) { if y + h > VPModern.H - VPModern.bot - 14 { newPage() } }
        func add(_ op: @escaping Op) { pages[pages.count - 1].append(op) }
        func add(_ ops: [Op]) { pages[pages.count - 1] += ops }
    }

    static func f(_ s: CGFloat, _ b: Bool = false) -> NSFont { R.font(s, bold: b) }
    static func t(_ s: String, _ font: NSFont, _ x: CGFloat, _ y: CGFloat, w: CGFloat = 500, c: NSColor = ink) -> Op {
        R.text(s, font, x: x, y: y, w: w, color: c)
    }
    static func box(_ r: CGRect, _ fill: NSColor?, radius: CGFloat = 7, stroke: NSColor? = nil, lw: CGFloat = 0.7) -> Op {
        { ctx in
            let p = CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil)
            if let fill { ctx.addPath(p); ctx.setFillColor(fill.cgColor); ctx.fillPath() }
            if let stroke { ctx.addPath(p); ctx.setStrokeColor(stroke.cgColor); ctx.setLineWidth(lw); ctx.strokePath() }
        }
    }
    static func hline(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ c: NSColor = line, lw: CGFloat = 0.6) -> Op {
        { ctx in ctx.setStrokeColor(c.cgColor); ctx.setLineWidth(lw)
            ctx.move(to: CGPoint(x: x, y: y)); ctx.addLine(to: CGPoint(x: x + w, y: y)); ctx.strokePath() }
    }
    /// Kleine Marke; gewählt = farbig gefüllt, sonst nur Umriss (bleibt auch s/w lesbar)
    static func chip(_ s: String, _ x: CGFloat, _ y: CGFloat, on: Bool, color: NSColor) -> (ops: [Op], w: CGFloat) {
        let font = f(8.5, on)
        let w = R.width(s, font) + 14
        let r = CGRect(x: x, y: y, width: w, height: 15)
        let ops: [Op] = [box(r, on ? color : nil, radius: 7.5, stroke: on ? nil : line),
                         t(s, font, x + 7, y + 1.6, w: w, c: on ? .white : NSColor(white: 0.62, alpha: 1))]
        return (ops, w)
    }

    static func writePDF(_ v: Node, customer: Node?, to url: URL) -> Bool {
        func val(_ k: String) -> String { VP.value(v, k, customer: customer) }
        func raw(_ k: String) -> String { v.props[VP.key(k)] ?? "" }
        func dash(_ s: String) -> String { s.isEmpty ? "–" : s }
        let doc = Doc()
        let res = VP.result(v)
        let ok = res == "io"
        let items = VP.sections.flatMap(\.items)
        let nIO = items.filter { raw($0.key) == "i.O." }.count
        let nNIO = items.filter { raw($0.key) == "n.i.O." }.count
        let nNV = items.filter { raw($0.key) == "n.v." }.count
        let erst = val("art") == "erst"

        // ---------- Seite 1: Titel + Übersicht ----------
        doc.add(t("PRÜFPROTOKOLL", f(9, true), L, doc.y, c: muted))
        doc.add(t("Verteiler Prüfung", f(28, true), L, doc.y + 12))
        doc.add(box(CGRect(x: L, y: doc.y + 52, width: 46, height: 4), accent, radius: 2))
        doc.add(t(erst ? "nach DIN VDE 0100-600 · Erstprüfung" : "nach DIN VDE 0105-100 · Wiederholungsprüfung",
                  f(11), L, doc.y + 63, c: muted))
        // Ergebnis-Badge rechts
        let bw: CGFloat = 170, bx = L + CW - bw, by = doc.y + 8
        let rc = ok ? green : red
        doc.add(box(CGRect(x: bx, y: by, width: bw, height: 62), rc.withAlphaComponent(0.09), radius: 10, stroke: rc.withAlphaComponent(0.35)))
        doc.add(t("ERGEBNIS", f(8, true), bx + 14, by + 10, c: rc))
        doc.add(t(ok ? "in Ordnung" : "nicht in Ordnung", f(16, true), bx + 14, by + 24, w: bw - 20, c: rc))
        doc.y += 100

        // Karten
        func card(_ title: String, _ rows: [(String, String)], x: CGFloat, y: CGFloat, w: CGFloat, labelW: CGFloat = 70) -> CGFloat {
            var h: CGFloat = 30
            var rowOps: [Op] = []
            for (k, s) in rows {
                let vh = max(15, R.height(dash(s), f(10.5, k.isEmpty), w: w - 24 - labelW))
                if !k.isEmpty { rowOps.append(t(k, f(9), x + 12, y + h + 1.5, w: labelW, c: muted)) }
                rowOps.append(t(dash(s), f(10.5, k.isEmpty), x + 12 + (k.isEmpty ? 0 : labelW), y + h, w: w - 24 - (k.isEmpty ? 0 : labelW)))
                h += vh + 5
            }
            h += 6
            doc.add(box(CGRect(x: x, y: y, width: w, height: h), soft, radius: 9))
            doc.add(box(CGRect(x: x, y: y + 12, width: 3, height: 12), accent, radius: 1.5))
            doc.add(t(title.uppercased(), f(8.5, true), x + 12, y + 12, w: w, c: muted))
            doc.add(rowOps)
            return h
        }
        let gap: CGFloat = 12, cw2 = (CW - gap) / 2
        let objekt = val("objekt").components(separatedBy: "\n")
        let h1 = card("Objekt", objekt.enumerated().map { ($0.offset == 0 ? "" : "", $0.element) }, x: L, y: doc.y, w: cw2)
        let h2 = card("Verteiler", [("", val("uv"))], x: L + cw2 + gap, y: doc.y, w: cw2)
        doc.y += max(h1, h2) + gap
        let h3 = card("Absicherung des Verteilers", [("Ort", val("abs_ort")), ("Leitung", val("abs_leitung")),
                                                     ("F Nr.", val("abs_fnr")), ("Sicherung", val("abs_sicherung"))], x: L, y: doc.y, w: cw2)
        let rt = raw("raumtemp")
        let h4 = card("Prüfung", [("Datum", val("datum")), ("Prüfer", val("pruefer")),
                                  ("Raumtemp.", rt.isEmpty ? "" : rt + " °C"),
                                  ("Zähler", [val("zaehler_nr"), val("zaehler_stand")].map(dash).joined(separator: "  ·  Stand ") )],
                      x: L + cw2 + gap, y: doc.y, w: cw2)
        doc.y += max(h3, h4) + gap
        var anl: [(String, String)] = [("Anlass", val("anlass")), ("Netz", [val("netz"), val("spannung")].filter { !$0.isEmpty }.joined(separator: "  ·  ")),
                                       ("Auftraggeber", val("auftraggeber"))]
        if val("betreiber") != val("auftraggeber") { anl.append(("Betreiber", val("betreiber"))) }
        if val("anlass") == "Erstprüfung" || !raw("errichter").isEmpty { anl.append(("Errichter", val("errichter"))) }
        var mg: [(String, String)] = [("Gerät", val("geraet")), ("Kalibr. bis", val("kalibrierung"))]
        if !raw("geraet2").isEmpty { mg += [("Gerät 2", raw("geraet2")), ("Kalibr. bis", raw("kalibrierung2"))] }
        let h5 = card("Anlage und Auftrag", anl, x: L, y: doc.y, w: cw2)
        let h6 = card("Messgeräte", mg, x: L + cw2 + gap, y: doc.y, w: cw2)
        doc.y += max(h5, h6) + gap

        // Kennzahlen
        let tw = (CW - 3 * gap) / 4
        let tiles: [(String, String, NSColor)] = [("\(items.count)", "Prüfpunkte", ink), ("\(nIO)", "i.O.", green),
                                                   ("\(nNIO)", "n.i.O.", red), ("\(nNV)", "n.v.", grey)]
        for (i, tl) in tiles.enumerated() {
            let x = L + CGFloat(i) * (tw + gap)
            doc.add(box(CGRect(x: x, y: doc.y, width: tw, height: 40), nil, radius: 9, stroke: line))
            doc.add(t(tl.0, f(18, true), x + 14, doc.y + 9, w: tw, c: tl.2))
            doc.add(t(tl.1, f(9), x + 14 + R.width(tl.0, f(18, true)) + 8, doc.y + 17, w: tw, c: muted))
        }
        doc.y += 40 + gap

        // Messgrößen am Verteiler
        let mh: CGFloat = 54
        doc.add(box(CGRect(x: L, y: doc.y, width: CW, height: mh), soft, radius: 9))
        doc.add(box(CGRect(x: L, y: doc.y + 12, width: 3, height: 12), accent, radius: 1.5))
        doc.add(t("STROMBELASTUNG ZULEITUNG  ·  ERDUNGSWIDERSTAND", f(8.5, true), L + 12, doc.y + 12, c: muted))
        let cols = ["L1", "L2", "L3", "N", "PE"]
        let cwM = (CW - 24) / 6
        for (i, l) in cols.enumerated() {
            let x = L + 12 + CGFloat(i) * cwM
            doc.add(t(l, f(9), x, doc.y + 30, c: muted))
            let s = raw("strom_" + l)
            doc.add(t(s.isEmpty ? "–" : s + " A", f(12, true), x + R.width(l, f(9)) + 5, doc.y + 28))
        }
        let e = val("erdung")
        doc.add(t("RE", f(9), L + 12 + 5 * cwM, doc.y + 30, c: muted))
        doc.add(t(e.isEmpty ? "–" : e + " " + val("erdung_einheit"), f(12, true), L + 12 + 5 * cwM + 18, doc.y + 28))
        doc.y += mh + gap

        // Bemerkungen (Kurzfassung auf Seite 1)
        let bem = raw("bemerkungen")
        if !bem.isEmpty {
            let bh = R.height(bem, f(10.5), w: CW - 28) + 40
            doc.add(box(CGRect(x: L, y: doc.y, width: CW, height: bh), nil, radius: 9, stroke: line))
            doc.add(box(CGRect(x: L, y: doc.y + 12, width: 3, height: 12), ok ? accent : red, radius: 1.5))
            doc.add(t("BEMERKUNGEN", f(8.5, true), L + 12, doc.y + 12, c: muted))
            doc.add(t(bem, f(10.5), L + 14, doc.y + 30, w: CW - 28))
            doc.y += bh + gap
        }

        // Legende unten, nur wenn Platz ist
        let ly = max(H - bot - 40, doc.y + 4)
        if ly + 22 <= H - bot {
            doc.add(hline(L, ly, CW))
            doc.add(t("i.O. = in Ordnung  ·  n.i.O. = nicht in Ordnung  ·  n.v. = nicht vorhanden  ·  H = Hinweis  ·  M = Mangel  ·  W = wesentlicher Mangel  ·  B = Bild Nr.",
                  f(8), L, ly + 8, w: CW, c: muted))
        }

        // ---------- Prüfpunkte ----------
        doc.newPage()
        let colL: CGFloat = 200, colS: CGFloat = 128
        for sec in VP.sections {
            doc.ensure(70)
            // Kopf
            doc.add(box(CGRect(x: L, y: doc.y, width: 22, height: 22), ink, radius: 6))
            doc.add(t("\(sec.number)", f(11, true), L + (sec.number == 1 ? 8.5 : 7.5), doc.y + 3.5, c: .white))
            doc.add(t(sec.title, f(14, true), L + 32, doc.y + 2, w: CW))
            let secN = sec.items.filter { raw($0.key) == "n.i.O." }.count
            let st = secN == 0 ? "alles in Ordnung" : "\(secN) × n.i.O."
            doc.add(t(st, f(9, true), L + CW - R.width(st, f(9, true)), doc.y + 7, c: secN == 0 ? green : red))
            doc.y += 30
            doc.add(t("PRÜFPUNKT", f(7.5, true), L + 10, doc.y, c: muted))
            doc.add(t("BEFUND", f(7.5, true), L + colL, doc.y, c: muted))
            doc.add(t("BEMERKUNG / WERT", f(7.5, true), L + colL + colS, doc.y, c: muted))
            doc.y += 13
            for (i, it) in sec.items.enumerated() {
                let state = raw(it.key)
                let name = it.lines[0], sub = it.lines.count > 1 ? it.lines[1] : ""
                var note: String
                if let u = it.unit {
                    let w = raw(it.key + ".wert")
                    note = [w.isEmpty ? "" : "\(w) \(u)", raw(it.key + ".bem")].filter { !$0.isEmpty }.joined(separator: "  ·  ")
                } else { note = raw(it.key + ".bem") }
                let refs = VP.photoRefs(v, it.key)
                if !refs.isEmpty { note = [note, "Bild \(refs)"].filter { !$0.isEmpty }.joined(separator: "  ·  ") }
                let noteW = CW - colL - colS - 10
                let rh = max(sub.isEmpty ? 24 : 34, R.height(note, f(9.5), w: noteW) + 12)
                doc.ensure(rh)
                if i % 2 == 0 { doc.add(box(CGRect(x: L, y: doc.y, width: CW, height: rh), soft, radius: 5)) }
                if state == "n.i.O." { doc.add(box(CGRect(x: L, y: doc.y + 4, width: 2.5, height: rh - 8), red, radius: 1.2)) }
                doc.add(t(name, f(10.5), L + 10, doc.y + 5, w: colL - 14))
                if !sub.isEmpty { doc.add(t(sub, f(8.5), L + 10, doc.y + 19, w: colL - 14, c: muted)) }
                var cx = L + colL
                let opts: [(String, String, NSColor)] = [("i.O.", "i.O.", green), ("n.i.O.", "n.i.O.", red)] + (it.nv ? [("n.v.", "n.v.", grey)] : [])
                for o in opts {
                    let c = chip(o.0, cx, doc.y + (rh - 15) / 2, on: state == o.1, color: o.2)
                    doc.add(c.ops); cx += c.w + 4
                }
                if let u = it.unit, note.isEmpty, state != "n.v." { note = "– \(u)" }
                doc.add(t(note, f(9.5, it.unit != nil), L + colL + colS, doc.y + 6, w: noteW, c: note.hasPrefix("–") ? muted : ink))
                doc.y += rh
            }
            doc.y += 18
        }

        // ---------- RCD-Auslösewerte ----------
        let rcs = VP.rcds(v)
        if !rcs.isEmpty {
            doc.ensure(90)
            doc.add(box(CGRect(x: L, y: doc.y, width: 22, height: 22), ink, radius: 6))
            doc.add(t("FI", f(9.5, true), L + 5, doc.y + 4.5, c: .white))
            doc.add(t("RCD-Prüfung", f(14, true), L + 32, doc.y + 2, w: CW)); doc.y += 32
            let hdr = ["RCD", "Typ", "In", "IΔN", "IΔ (Auslösestrom)", "tA (Auslösezeit)", "UB"]
            let wts: [CGFloat] = [1.2, 0.7, 0.8, 0.8, 1.4, 1.4, 0.8]
            let tw = wts.reduce(0, +)
            func rowT(_ cells: [String], _ bold: Bool, _ y: CGFloat) {
                var x = L + 10
                for (i, c) in cells.enumerated() {
                    doc.add(t(bold ? c.uppercased() : c, f(bold ? 7.5 : 10, bold || i == 0), x, y, w: (CW - 20) * wts[i] / tw, c: bold ? muted : ink))
                    x += (CW - 20) * wts[i] / tw
                }
            }
            rowT(hdr, true, doc.y); doc.y += 14
            for (i, r) in rcs.enumerated() {
                doc.ensure(24)
                if i % 2 == 0 { doc.add(box(CGRect(x: L, y: doc.y, width: CW, height: 24), soft, radius: 5)) }
                rowT(r, false, doc.y + 6); doc.y += 24
            }
            doc.y += 18
        }

        // ---------- Mängelliste ----------
        let defs = VP.defects(v)
        if !defs.isEmpty {
            doc.ensure(90)
            doc.add(box(CGRect(x: L, y: doc.y, width: 22, height: 22), red, radius: 6))
            doc.add(t("!", f(11, true), L + 9, doc.y + 3.5, c: .white))
            doc.add(t("Mängelliste", f(14, true), L + 32, doc.y + 2, w: CW))
            let cnt = "\(defs.count) Mängel"
            doc.add(t(cnt, f(9, true), L + CW - R.width(cnt, f(9, true)), doc.y + 7, c: red))
            doc.y += 30
            let cN: CGFloat = 26, cS: CGFloat = 34, cT: CGFloat = 200
            let mW = CW - cN - cS - cT - 14
            doc.add(t("NR.", f(7.5, true), L + 8, doc.y, c: muted))
            doc.add(t("STUFE", f(7.5, true), L + cN, doc.y, c: muted))
            doc.add(t("MANGEL", f(7.5, true), L + cN + cS + 6, doc.y, c: muted))
            doc.add(t("MASSNAHME ZUR BESEITIGUNG", f(7.5, true), L + cN + cS + cT + 10, doc.y, c: muted))
            doc.y += 13
            for (i, dd) in defs.enumerated() {
                let st = VP.stufe(v, dd)
                let title = dd.title + (dd.refs.isEmpty ? "" : "  ·  Bild \(dd.refs)")
                let meas = VP.measure(v, dd)
                let rh = max(R.height(title, f(10, true), w: cT - 4) + (dd.detail.isEmpty ? 0 : R.height(dd.detail, f(9), w: cT - 4)),
                             R.height(meas, f(9.5), w: mW)) + 14
                doc.ensure(rh)
                if i % 2 == 0 { doc.add(box(CGRect(x: L, y: doc.y, width: CW, height: rh), soft, radius: 5)) }
                let sc: NSColor = st == "W" ? red : st == "H" ? grey : NSColor(calibratedRed: 0.85, green: 0.5, blue: 0.1, alpha: 1)
                doc.add(t("\(i + 1)", f(10, true), L + 8, doc.y + 7))
                let c = chip(st, L + cN, doc.y + 6, on: true, color: sc); doc.add(c.ops)
                doc.add(t(title, f(10, true), L + cN + cS + 6, doc.y + 7, w: cT - 4))
                if !dd.detail.isEmpty { doc.add(t(dd.detail, f(9), L + cN + cS + 6, doc.y + 7 + R.height(title, f(10, true), w: cT - 4), w: cT - 4, c: muted)) }
                doc.add(t(meas, f(9.5), L + cN + cS + cT + 10, doc.y + 7, w: mW))
                doc.y += rh
            }
            doc.add(t("H = Hinweis  ·  M = Mangel  ·  W = wesentlicher Mangel (Gefahr, sofort beseitigen)", f(8), L, doc.y + 6, w: CW, c: muted))
            doc.y += 30
        }

        // ---------- Abschluss ----------
        doc.ensure(260)
        // Nächste Prüfung
        doc.add(box(CGRect(x: L, y: doc.y, width: CW, height: 46), soft, radius: 9))
        doc.add(box(CGRect(x: L, y: doc.y + 12, width: 3, height: 12), accent, radius: 1.5))
        doc.add(t("NÄCHSTE PRÜFUNG", f(8.5, true), L + 12, doc.y + 12, c: muted))
        doc.add(t("Empfohlene Frist \(val("frist")) Monate", f(10), L + 12, doc.y + 26, c: ink))
        let np = val("naechste")
        doc.add(t(np.isEmpty ? "–" : np, f(16, true), L + CW - 14 - R.width(np.isEmpty ? "–" : np, f(16, true)), doc.y + 13))
        doc.y += 46 + 18
        doc.add(box(CGRect(x: L, y: doc.y, width: 22, height: 22), ink, radius: 6))
        doc.add(t("✓", f(11, true), L + 6, doc.y + 3.5, c: .white))
        doc.add(t("Ergebnis und Unterschrift", f(14, true), L + 32, doc.y + 2, w: CW))
        doc.y += 34
        let y0 = doc.y
        let d = UserDefaults.standard
        let firma = [d.string(forKey: "an.firma"), d.string(forKey: "an.anschrift"), d.string(forKey: "an.plzort")]
            .compactMap { $0 }.filter { !$0.isEmpty }
        let block = firma
        let boxH: CGFloat = 150
        // links: Ergebnis
        doc.add(box(CGRect(x: L, y: y0, width: cw2, height: boxH), rc.withAlphaComponent(0.07), radius: 10, stroke: rc.withAlphaComponent(0.3)))
        doc.add(t("ERGEBNIS DER GEPRÜFTEN ANLAGE", f(8.5, true), L + 14, y0 + 14, w: cw2, c: rc))
        let c1 = chip("in Ordnung", L + 14, y0 + 38, on: ok, color: green)
        let c2 = chip("nicht in Ordnung", L + 14 + c1.w + 6, y0 + 38, on: !ok, color: red)
        doc.add(c1.ops); doc.add(c2.ops)
        let txt = ok ? "Die Anlage ist bei der Prüfung ohne Mängel befunden worden."
                     : "Bei der Prüfung wurden \(nNIO) Punkte als nicht in Ordnung festgestellt. Einstufung und Maßnahmen siehe Mängelliste."
        doc.add(t(txt, f(10), L + 14, y0 + 64, w: cw2 - 28, c: ink))
        // rechts: Firma, Prüfer, Unterschrift
        let rx = L + cw2 + gap
        doc.add(box(CGRect(x: rx, y: y0, width: cw2, height: boxH), soft, radius: 10))
        for (i, l) in block.enumerated() { doc.add(t(l, f(i == 0 ? 11 : 10, i == 0), rx + 14, y0 + 14 + CGFloat(i) * 15, w: cw2 - 28, c: i == 0 ? ink : muted)) }
        doc.add(t("Prüfer", f(8.5), rx + 14, y0 + 68, c: muted))
        doc.add(t(val("pruefer"), f(11, true), rx + 14, y0 + 80, w: cw2 - 28))
        doc.add(hline(rx + 14, y0 + boxH - 26, cw2 - 28, ink, lw: 0.6))
        doc.add(t("Datum, Unterschrift", f(8.5), rx + 14, y0 + boxH - 22, c: muted))
        doc.y = y0 + boxH + 16

        // ---------- Bilder ----------
        let bilder: [Remark] = {
            guard let s = v.props[VP.key("bilder")], let dd = s.data(using: .utf8) else { return [] }
            return (try? JSONDecoder().decode([Remark].self, from: dd)) ?? []
        }()
        if !bilder.isEmpty {
            doc.newPage()
            doc.add(box(CGRect(x: L, y: doc.y, width: 22, height: 22), accent, radius: 6))
            doc.add(t("B", f(11, true), L + 7, doc.y + 3.5, c: ink))
            doc.add(t("Bilder", f(14, true), L + 32, doc.y + 2, w: CW)); doc.y += 34
            // Raster mit zwei Spalten: Foto in Rahmen, darunter Nummer und Zuordnung
            let gapB: CGFloat = 14, cellW = (CW - gapB) / 2, imgH: CGFloat = 250, capF = f(9, true)
            let imgs = bilder.enumerated().compactMap { i, b in Remarks.imageURL(b).flatMap { NSImage(contentsOf: $0) }.map { (i, b, $0) } }
            var k = 0
            while k < imgs.count {
                let pair = Array(imgs[k..<min(k + 2, imgs.count)]); k += pair.count
                let caps = pair.map { "B\($0.0 + 1)" + (VP.photoCaption($0.1).isEmpty ? "" : "  ·  " + VP.photoCaption($0.1)) }
                let capH = caps.map { R.height($0, capF, w: cellW - 4) }.max() ?? 12
                doc.ensure(imgH + 20 + capH + 8)
                let yy = doc.y
                for (j, it) in pair.enumerated() {
                    let x = L + CGFloat(j) * (cellW + gapB), img = it.2
                    doc.add(box(CGRect(x: x, y: yy, width: cellW, height: imgH + 12), soft, radius: 8, stroke: line))
                    let sc = min((cellW - 12) / img.size.width, imgH / img.size.height)
                    let w = img.size.width * sc, h = img.size.height * sc
                    let r = CGRect(x: x + (cellW - w) / 2, y: yy + 6 + (imgH - h) / 2, width: w, height: h)
                    doc.add { ctx in
                        NSGraphicsContext.saveGraphicsState()
                        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
                        img.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
                        NSGraphicsContext.restoreGraphicsState()
                    }
                    doc.add(t(caps[j], capF, x + 2, yy + imgH + 18, w: cellW - 4))
                }
                doc.y = yy + imgH + 18 + capH + 16
            }
        }

        // ---------- Ausgabe ----------
        var mb = CGRect(x: 0, y: 0, width: W, height: H)
        guard let ctx = CGContext(url as CFURL, mediaBox: &mb, nil) else { return false }
        let total = doc.pages.count, head = R.briefkopf
        for (i, ops) in doc.pages.enumerated() {
            ctx.beginPDFPage(nil); ctx.saveGState()
            ctx.translateBy(x: 0, y: H); ctx.scaleBy(x: 1, y: -1)
            if let head {
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
                let hw = CW + 20, hh = hw * head.size.height / head.size.width
                head.draw(in: CGRect(x: (W - hw) / 2, y: 18, width: hw, height: hh), from: .zero, operation: .sourceOver,
                          fraction: 1, respectFlipped: true, hints: nil)
                NSGraphicsContext.restoreGraphicsState()
            }
            for op in ops { op(ctx) }
            let fy = H - bot + 14
            hline(L, fy, CW)(ctx)
            box(CGRect(x: L, y: fy - 1, width: 30, height: 2), accent, radius: 1)(ctx)
            t("Verteiler Prüfung  ·  \(val("uv"))  ·  \(val("datum"))", f(8), L, fy + 6, w: CW, c: muted)(ctx)
            let p = "Seite \(i + 1) von \(total)"
            t(p, f(8, true), L + CW - R.width(p, f(8, true)), fy + 6, c: ink)(ctx)
            ctx.restoreGState(); ctx.endPDFPage()
        }
        // Messwerte: ETC-Messwerttabelle (nur dieser Verteiler), wie im klassischen Protokoll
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
