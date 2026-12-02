import AppKit

enum Report {
    static func esc(_ s: String?) -> String {
        (s ?? "")
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    static func statusCell(_ s: Status) -> String {
        let color: String
        switch s {
        case .ok: color = "#1a7f37"
        case .fail: color = "#c62828"
        case .open: color = "#777777"
        }
        return "<td style=\"color:\(color);font-weight:bold\">\(s.text)</td>"
    }

    static func v(_ p: [String: String], _ k: String) -> String {
        let s = p[k] ?? ""
        return s.isEmpty ? "—" : esc(s)
    }

    static func html(for customer: Node) -> String {
        let p = customer.props
        var h = """
        <html><head><meta charset="utf-8"><style>
        body { font-family: Helvetica; font-size: 9pt; color: #111; }
        h1 { font-size: 16pt; margin: 0 0 4pt 0; }
        h2 { font-size: 12pt; margin: 14pt 0 4pt 0; }
        h3 { font-size: 10pt; margin: 10pt 0 4pt 0; }
        table { border-collapse: collapse; width: 100%; }
        td, th { border: 1px solid #999; padding: 2pt 4pt; text-align: left; }
        th { background: #e8e8e8; font-size: 8pt; }
        .rcd td { background: #f3f6fb; }
        .small { font-size: 7.5pt; color: #555; }
        </style></head><body>
        <h1>Prüfprotokoll Elektrische Anlage</h1>
        <div class="small">nach DIN VDE 0100-600 / DIN VDE 0105-100 · Protokoll-Nr. \(v(p, "protokollnr"))</div><br>
        \(contractor())
        <table>
        <tr><th>Kunde</th><td>\(esc(customer.name))</td><th>Prüfdatum</th><td>\(v(p, "datum"))</td></tr>
        <tr><th>Adresse</th><td>\(v(p, "adresse")) \(esc(p["plz"])) \(esc(p["ort"]))</td><th>Prüfer</th><td>\(v(p, "pruefer"))</td></tr>
        <tr><th>Ansprechpartner</th><td>\(v(p, "ansprechpartner"))</td><th>Messgerät</th><td>\(v(p, "messgeraet"))</td></tr>
        <tr><th>Auftrags-Nr.</th><td>\(v(p, "auftrag"))</td><th>Prüfgrund</th><td>\(v(p, "pruefgrund"))</td></tr>
        <tr><th>Netzform</th><td>\(v(p, "netz"))</td><th>Nennspannung</th><td>\(v(p, "spannung")) V</td></tr>
        <tr><th>Prüfung Beginn</th><td>\(v(p, "beginn"))</td><th>Prüfung Ende</th><td>\(v(p, "ende"))</td></tr>
        <tr><th>Messgerät kalibriert bis</th><td>\(v(p, "kalibrierung"))</td><th>Nächste Prüfung</th><td>\(v(p, "naechste"))</td></tr>
        </table>
        """

        var defects: [String] = []

        // alle Verteiler finden, egal wie tief (Liegenschaft › Gebäude › Ebene › Raum …)
        func walk(_ n: Node, _ path: [String]) {
            if n.kind == .verteiler {
                h += "<h3>\(esc((path + [n.name]).joined(separator: " › ")))"
                if let o = n.props["ort"], !o.isEmpty { h += " – \(esc(o))" }
                h += "</h3>"
                h += """
                <table><tr><th>Nr.</th><th>Stromkreis</th><th>Leitung</th><th>Schutzorgan</th>
                <th>RLO [Ω]</th><th>RISO [MΩ]</th><th>Zs [Ω]</th><th>Ik L-PE [A]</th><th>ZL-N [Ω]</th><th>Ik L-N [A]</th>
                <th>Besicht.</th><th>Erprob.</th><th>Ergebnis</th></tr>
                """
                for item in n.children {
                    if item.kind == .rcd {
                        h += rcdRow(item, &defects, location: "\(n.name) / \(item.name)")
                        for sk in item.children where sk.kind == .stromkreis {
                            h += circuitRow(sk, &defects, location: "\(n.name) / \(sk.name)", rcd: item)
                        }
                    } else if item.kind == .stromkreis {
                        h += circuitRow(item, &defects, location: "\(n.name) / \(item.name)", rcd: nil)
                    }
                }
                h += "</table>"
                return
            }
            for c in n.children { walk(c, path + [n.name]) }
        }
        for c in customer.children { walk(c, []) }

        h += checklists(p)
        for list in Checklist.allCases where list != .protokollierung {
            for item in list.items where p[Checklist.key(list, item)] == "n.i.O." {
                defects.append("\(list.title): \(esc(item)) nicht in Ordnung")
            }
        }

        // Meldungen des Prüfgeräts (Dokumentationstexte)
        let reps = customer.allNodes.flatMap { n in DeviceData.reports(n).map { (n.name, $0) } }
        if !reps.isEmpty {
            h += "<h3>Dokumentationstexte (Prüfgerät)</h3><table><tr><th>Objekt</th><th>Art</th><th>Datum</th><th>Text</th></tr>"
            for (name, r) in reps {
                h += "<tr><td>\(esc(name))</td><td>\(esc(r.type))</td><td>\(esc(r.date))</td><td>\(esc(r.text))</td></tr>"
            }
            h += "</table>"
        }
        let remarks = customer.allNodes.compactMap { n -> String? in
            guard let b = n.props["bemerkung"], !b.isEmpty else { return nil }
            return n.kind == .kunde ? esc(b) : "\(esc(n.name)): \(esc(b))"
        }
        if !remarks.isEmpty {
            h += "<h3>Bemerkungen</h3><ul>" + remarks.map { "<li>\($0)</li>" }.joined() + "</ul>"
        }

        let overall = Eval.subtreeStatus(customer)
        h += "<h2>Ergebnis</h2><table><tr><th>Gesamtergebnis</th>\(statusCell(overall))</tr></table>"
        if !defects.isEmpty {
            h += "<h3>Festgestellte Mängel</h3><ul>"
            for d in defects { h += "<li>\(d)</li>" }
            h += "</ul>"
        }
        h += """
        <br><br><table>
        <tr><td style="height:36pt;vertical-align:bottom">\(esc(p["protokollort"].flatMap { $0.isEmpty ? nil : $0 + ", " } ?? ""))\(esc(p["ende"] ?? p["datum"]))<br>Ort, Datum</td>
        <td style="vertical-align:bottom">Unterschrift Prüfer</td>
        <td style="vertical-align:bottom">Unterschrift Auftraggeber</td></tr></table>
        <p class="small">Die automatische Bewertung verwendet vereinfachte Grenzwerte. Die Beurteilung und
        Verantwortung liegt bei der prüfenden Elektrofachkraft.</p>
        </body></html>
        """
        return h
    }

    /// Mängel sammeln; die Gerätebewertung nur, wenn sie nicht schon durch eine eigene Prüfung abgedeckt ist
    static func addDefects(_ checks: [Check], _ defects: inout [String], _ location: String) {
        let fails = checks.filter { $0.status == .fail }
        let own = fails.filter { $0.label != "Bewertung Prüfgerät" }
        for c in own {
            defects.append("\(esc(location)): \(esc(c.label)) \(esc(c.value)) (Grenzwert \(esc(c.limit)))")
        }
        if own.isEmpty, let d = fails.first(where: { $0.label == "Bewertung Prüfgerät" }) {
            defects.append("\(esc(location)): Prüfgerät meldet \(esc(d.value))")
        }
    }

    static func contractor() -> String {
        let d = UserDefaults.standard
        let f = d.string(forKey: "an.firma") ?? ""
        guard !f.isEmpty else { return "" }
        let addr = [d.string(forKey: "an.anschrift"), d.string(forKey: "an.plzort"), d.string(forKey: "an.telefon")]
            .compactMap { $0 }.filter { !$0.isEmpty }.map { esc($0) }.joined(separator: " · ")
        return "<p><b>Auftragnehmer:</b> \(esc(f))\(addr.isEmpty ? "" : " · " + addr)</p>"
    }

    static func checklists(_ p: [String: String]) -> String {
        var h = ""
        for list in Checklist.allCases {
            let rows = list.items.compactMap { item -> String? in
                guard let val = p[Checklist.key(list, item)], !val.isEmpty else { return nil }
                let color = (val == "n.i.O." || val == "nein") ? "#c62828" : (val == "entfällt" ? "#777777" : "#1a7f37")
                return "<tr><td>\(esc(item))</td><td style=\"color:\(color);font-weight:bold;width:60pt\">\(esc(val))</td></tr>"
            }
            if rows.isEmpty { continue }
            h += "<h3>\(list.title)</h3><table>" + rows.joined() + "</table>"
        }
        return h
    }

    static func rcdRow(_ n: Node, _ defects: inout [String], location: String) -> String {
        let p = n.props
        let checks = Eval.checks(for: n)
        addDefects(checks, &defects, location)
        var desc = "RCD Typ \(v(p, "typ")), IΔN \(v(p, "idn")) mA, \(v(p, "inenn")) A"
        if let pole = p["pole"], !pole.isEmpty { desc += ", \(esc(pole))-polig" }
        let meas = "IΔ \(v(p, "ia")) mA · tA \(v(p, "ta")) ms · UΔN \(v(p, "ul")) V · Prüftaste \(v(p, "taste"))"
        return "<tr class=\"rcd\"><td>FI</td><td>\(esc(n.name))</td><td colspan=\"2\">\(desc)</td>"
            + "<td colspan=\"8\">\(meas)</td>\(statusCell(Eval.status(of: checks)))</tr>"
    }

    static func circuitRow(_ n: Node, _ defects: inout [String], location: String, rcd: Node?) -> String {
        let p = n.props
        let checks = Eval.checks(for: n)
        addDefects(checks, &defects, location)
        var leitung = "\(v(p, "leitung")) \(v(p, "adern"))×\(v(p, "querschnitt"))"
        if let pe = p["pe"], !pe.isEmpty { leitung += "/\(esc(pe))" }
        var schutz = "\(v(p, "char"))\(v(p, "inenn"))"
        if let r = rcd { schutz += " + \(esc(r.name))" }
        return "<tr><td>\(v(p, "nr"))</td><td>\(esc(n.name))</td><td>\(leitung)</td><td>\(schutz)</td>"
            + "<td>\(v(p, "rlo"))</td><td>\(v(p, "riso"))</td><td>\(v(p, "zs"))</td><td>\(v(p, "ik"))</td><td>\(v(p, "zln"))</td><td>\(v(p, "ikln"))</td>"
            + "<td>\(v(p, "sicht"))</td><td>\(v(p, "erprobung"))</td>\(statusCell(Eval.status(of: checks)))</tr>"
    }

    /// HTML → mehrseitiges A4-PDF (quer)
    @MainActor
    static func writePDF(html: String, to url: URL) -> Bool {
        guard let data = html.data(using: .utf8),
              let attr = try? NSAttributedString(
                data: data,
                options: [.documentType: NSAttributedString.DocumentType.html,
                          .characterEncoding: String.Encoding.utf8.rawValue],
                documentAttributes: nil)
        else { return false }

        let info = NSPrintInfo(dictionary: [.jobSavingURL: url])
        info.paperSize = NSSize(width: 842, height: 595)
        info.orientation = .landscape
        info.topMargin = 36; info.bottomMargin = 36
        info.leftMargin = 36; info.rightMargin = 36
        info.horizontalPagination = .fit
        info.verticalPagination = .automatic
        info.isHorizontallyCentered = false
        info.isVerticallyCentered = false
        info.jobDisposition = .save

        let width = info.paperSize.width - info.leftMargin - info.rightMargin
        let tv = NSTextView(frame: NSRect(x: 0, y: 0, width: width, height: 100))
        tv.textStorage?.setAttributedString(attr)
        tv.isVerticallyResizable = true
        tv.textContainer?.widthTracksTextView = true
        if let lm = tv.layoutManager, let tc = tv.textContainer {
            lm.ensureLayout(for: tc)
            let used = lm.usedRect(for: tc)
            tv.setFrameSize(NSSize(width: width, height: ceil(used.height) + 20))
        }

        let op = NSPrintOperation(view: tv, printInfo: info)
        op.showsPrintPanel = false
        op.showsProgressPanel = false
        return op.run()
    }
}
