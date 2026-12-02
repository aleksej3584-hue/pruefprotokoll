import AppKit

/// Code 39 (vom Barcodeleser des PROFITEST lesbar)
enum Code39 {
    // n = schmal, w = breit; 9 Elemente (Strich, Lücke, Strich …)
    static let table: [Character: String] = [
        "0": "nnnwwnwnn", "1": "wnnwnnnnw", "2": "nnwwnnnnw", "3": "wnwwnnnnn", "4": "nnnwwnnnw",
        "5": "wnnwwnnnn", "6": "nnwwwnnnn", "7": "nnnwnnwnw", "8": "wnnwnnwnn", "9": "nnwwnnwnn",
        "A": "wnnnnwnnw", "B": "nnwnnwnnw", "C": "wnwnnwnnn", "D": "nnnnwwnnw", "E": "wnnnwwnnn",
        "F": "nnwnwwnnn", "G": "nnnnnwwnw", "H": "wnnnnwwnn", "I": "nnwnnwwnn", "J": "nnnnwwwnn",
        "K": "wnnnnnnww", "L": "nnwnnnnww", "M": "wnwnnnnwn", "N": "nnnnwnnww", "O": "wnnnwnnwn",
        "P": "nnwnwnnwn", "Q": "nnnnnnwww", "R": "wnnnnnwwn", "S": "nnwnnnwwn", "T": "nnnnwnwwn",
        "U": "wwnnnnnnw", "V": "nwwnnnnnw", "W": "wwwnnnnnn", "X": "nwnnwnnnw", "Y": "wwnnwnnnn",
        "Z": "nwwnwnnnn", "-": "nwnnnnwnw", ".": "wwnnnnwnn", " ": "nwwnnnwnn", "*": "nwnnwnwnn",
        "$": "nwnwnwnnn", "/": "nwnwnnnwn", "+": "nwnnnwnwn", "%": "nnnwnwnwn",
    ]

    /// Strichmuster als Folge von (schwarz?, Breite in Moduleinheiten)
    static func pattern(_ text: String) -> [(Bool, Int)] {
        let s = "*" + text.uppercased().filter { table[$0] != nil && $0 != "*" } + "*"
        var out: [(Bool, Int)] = []
        for (ci, c) in s.enumerated() {
            for (i, e) in table[c]!.enumerated() { out.append((i % 2 == 0, e == "w" ? 3 : 1)) }
            if ci < s.count - 1 { out.append((false, 1)) }
        }
        return out
    }

    static func draw(_ text: String, in rect: CGRect, ctx: CGContext) {
        let p = pattern(text)
        let units = p.reduce(0) { $0 + $1.1 }
        let module = rect.width / CGFloat(units)
        var x = rect.minX
        ctx.setFillColor(NSColor.black.cgColor)
        for (black, w) in p {
            let bw = CGFloat(w) * module
            if black { ctx.fill(CGRect(x: x, y: rect.minY, width: bw, height: rect.height)) }
            x += bw
        }
    }
}

/// Barcodeliste aller Objekte eines Kunden (Nr., Art, Identnummer, Objekt, Text, Barcode)
@MainActor
enum BarcodeList {
    static func kindName(_ n: Node) -> String {
        ETCFormat.tagTitles[n.props["etc.tag"] ?? ""] ?? n.kind.title
    }

    static func ident(_ n: Node) -> String {
        if let id = n.props["etc.id"], !id.isEmpty { return id }
        let prefix = ETCFormat.idPrefix[ETCFormat.tag(for: n)] ?? "X"
        return prefix + String(format: "%07d", Int(n.props["ident"] ?? "") ?? 0)
    }

    static func writePDF(_ customer: Node, to url: URL) -> Bool {
        let inch: CGFloat = 72
        let cols: [CGFloat] = [0.43307, 0.59055, 0.90551, 1.49606, 1.37795, 2.96317].map { $0 * inch }
        let headers = ["Nr.", "Art", "Identnummer", "Objekt", "Text", "Barcode"]
        let nodes = customer.props["etc.synthetic"] == "1" ? customer.children.flatMap { $0.allNodes } : customer.allNodes
        let rows = nodes.enumerated().map { i, n -> [String] in
            [String(i + 1), kindName(n), ident(n), n.name, n.props["bemerkung"] ?? n.props["ort"] ?? "", ident(n)]
        }
        var box = CGRect(x: 0, y: 0, width: 595.3, height: 841.9)
        guard let ctx = CGContext(url as CFURL, mediaBox: &box, nil) else { return false }
        let left: CGFloat = (box.width - cols.reduce(0, +)) / 2
        let headH = 0.24997 * inch, rowH = 0.3937 * inch
        let top: CGFloat = 70, bottom: CGFloat = box.height - 50
        let perPage = Int((bottom - top - headH) / rowH)
        let pages = max(1, Int(ceil(Double(rows.count) / Double(perPage))))
        func font(_ size: CGFloat, bold: Bool = false) -> NSFont {
            NSFont(name: bold ? "Calibri-Bold" : "Calibri", size: size) ?? (bold ? .boldSystemFont(ofSize: size) : .systemFont(ofSize: size))
        }
        func text(_ s: String, _ r: CGRect, _ f: NSFont, align: NSTextAlignment = .left) {
            let ps = NSMutableParagraphStyle(); ps.alignment = align; ps.lineBreakMode = .byTruncatingTail
            let a = NSAttributedString(string: s, attributes: [.font: f, .paragraphStyle: ps, .foregroundColor: NSColor.black])
            let h = a.boundingRect(with: r.size, options: [.usesLineFragmentOrigin]).height
            a.draw(with: CGRect(x: r.minX + 3, y: r.midY - h / 2, width: r.width - 6, height: h + 1), options: [.usesLineFragmentOrigin])
        }
        for page in 0..<pages {
            ctx.beginPDFPage(nil)
            ctx.translateBy(x: 0, y: box.height); ctx.scaleBy(x: 1, y: -1)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
            text("Barcodeliste – \(customer.name)", CGRect(x: left, y: 30, width: 400, height: 24), font(16, bold: true))
            var y = top
            var x = left
            ctx.setStrokeColor(NSColor.gray.cgColor); ctx.setLineWidth(0.5)
            for (i, w) in cols.enumerated() {
                let r = CGRect(x: x, y: y, width: w, height: headH)
                ctx.setFillColor(NSColor(calibratedWhite: 0.92, alpha: 1).cgColor); ctx.fill(r); ctx.stroke(r)
                text(headers[i], r, font(8, bold: true)); x += w
            }
            y += headH
            for row in rows.dropFirst(page * perPage).prefix(perPage) {
                x = left
                for (i, w) in cols.enumerated() {
                    let r = CGRect(x: x, y: y, width: w, height: rowH)
                    ctx.stroke(r)
                    if i == 5 {
                        Code39.draw(row[5], in: r.insetBy(dx: 6, dy: 5), ctx: ctx)
                    } else {
                        text(row[i], r, font(8))
                    }
                    x += w
                }
                y += rowH
            }
            text("Seite \(page + 1) von \(pages)", CGRect(x: left, y: box.height - 35, width: cols.reduce(0, +), height: 14),
                 font(8), align: .right)
            NSGraphicsContext.restoreGraphicsState()
            ctx.endPDFPage()
        }
        ctx.closePDF()
        return true
    }
}

/// Export der Messwerte und Objekte als CSV (Semikolon, UTF-8 mit BOM – öffnet direkt in Excel/Numbers)
@MainActor
enum CSVExport {
    static func write(_ customer: Node, to url: URL) throws {
        func q(_ s: String) -> String {
            s.contains(";") || s.contains("\"") || s.contains("\n") ? "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : s
        }
        var lines: [String] = []
        let head = ["Pfad", "Objektart", "Identnummer", "Bezeichnung", "Nr.", "Leitungsart", "Leiteranzahl", "Querschnitt",
                    "Charakteristik", "Nennstrom", "Zs [Ω]", "Ik L-PE [A]", "ZL-N [Ω]", "Ik L-N [A]", "RISO [MΩ]", "RLO [Ω]",
                    "RE [Ω]", "RCD Typ", "IΔN [mA]", "IΔ [mA]", "tA [ms]", "UΔN [V]", "Besichtigung", "Erprobung",
                    "Bewertung", "Bemerkung"]
        lines.append(head.joined(separator: ";"))
        func walk(_ n: Node, _ path: [String]) {
            let p = n.props
            let status: String = (n.kind == .stromkreis || n.kind == .rcd) ? Eval.status(of: n).text : ""
            let cells = [path.joined(separator: " › "), BarcodeList.kindName(n), BarcodeList.ident(n), n.name, p["nr"] ?? "",
                         p["leitung"] ?? "", p["adern"] ?? "", p["querschnitt"] ?? "", p["char"] ?? "", p["inenn"] ?? "",
                         p["zs"] ?? "", p["ik"] ?? "", p["zln"] ?? "", p["ikln"] ?? "", p["riso"] ?? "", p["rlo"] ?? "",
                         p["re"] ?? "", n.kind == .rcd ? (p["typ"] ?? "") : "", p["idn"] ?? "", p["ia"] ?? "", p["ta"] ?? "",
                         p["ul"] ?? "", p["sicht"] ?? "", p["erprobung"] ?? "", status, p["bemerkung"] ?? ""]
            lines.append(cells.map(q).joined(separator: ";"))
            for c in n.children { walk(c, path + [n.name]) }
        }
        walk(customer, [])
        var data = Data([0xEF, 0xBB, 0xBF])
        data.append(Data(lines.joined(separator: "\r\n").utf8))
        try data.write(to: url, options: .atomic)
    }
}
