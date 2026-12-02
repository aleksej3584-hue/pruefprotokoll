import SwiftUI
import AppKit

@MainActor
final class DeviceModel: ObservableObject {
    @Published var ports: [DeviceLink.Port] = []
    @Published var port: String = ""
    @Published var ident: DeviceLink.Ident?
    @Published var busy = false
    @Published var progress: Double?
    @Published var log: [String] = []
    @Published var screen: [[Bool]]?
    @Published var showLists = false
    @Published var showSequences = false

    func refresh() {
        ports = DeviceLink.ports()
        if !ports.contains(where: { $0.path == port }) { port = ports.first?.path ?? "" }
    }

    func append(_ s: String) {
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss"
        log.append("\(f.string(from: Date()))  \(s)")
    }

    private func run(_ title: String, _ work: @escaping (@escaping (String) -> Void) throws -> Void) {
        guard !port.isEmpty else { append("Kein Prüfgerät gefunden. USB-Kabel stecken und Gerät einschalten."); return }
        busy = true
        append(title)
        let logger: (String) -> Void = { s in Task { @MainActor in self.append(s) } }
        DispatchQueue.global(qos: .userInitiated).async {
            do { try work(logger) }
            catch { logger("FEHLER: \(error.localizedDescription)") }
            Task { @MainActor in self.busy = false; self.progress = nil }
        }
    }

    func readIdent() {
        let p = port
        run("Geräteinfo lesen …") { log in
            let link = DeviceLink(path: p)
            link.log = log
            try link.open()
            defer { link.close() }
            let i = try link.readIdent()
            Task { @MainActor in self.ident = i }
            log("\(i.manufacturer) \(i.summary)")
            log("Kalibriert: \(i.calibdate), nächste Kalibrierung: \(i.recalibdate), Datum im Gerät: \(link.readClock())")
        }
    }

    func setClock() {
        let p = port
        run("Uhr des Prüfgeräts stellen …") { log in
            let link = DeviceLink(path: p); link.log = log
            try link.open(); defer { link.close() }
            log("Gerätezeit jetzt: \(try link.setClock())")
        }
    }

    func light(_ on: Bool) {
        let p = port
        run(on ? "Displaybeleuchtung an" : "Displaybeleuchtung aus") { log in
            let link = DeviceLink(path: p); link.log = log
            try link.open(); defer { link.close() }
            try link.setLight(on)
        }
    }

    func readScreen() {
        let p = port
        run("Displayinhalt holen …") { log in
            let link = DeviceLink(path: p); link.log = log
            try link.open(); defer { link.close() }
            let px = try link.screen()
            Task { @MainActor in self.screen = px }
        }
    }

    func saveSequences() {
        let p = port
        run("Prüfsequenzen sichern …") { log in _ = try DeviceSync.downloadSequences(port: p, log: log) }
    }

    func download(into store: Store, ui: UIState) {
        let p = port
        run("Daten vom Prüfgerät holen …") { log in
            let d = try DeviceSync.download(port: p, log: log) { lines in
                Task { @MainActor in self.progress = nil; _ = lines }
            }
            Task { @MainActor in
                self.ident = d.ident
                do {
                    let results = try store.importDevice(from: d.file)
                    var lines: [String] = []
                    for m in results {
                        lines.append(m.createdCustomer
                            ? "Neu angelegt: „\(m.customer)“ mit \(m.measurements) Messungen."
                            : "In „\(m.customer)“ übernommen: \(m.measurements) Messungen, \(m.newObjects) neue Einträge.")
                        if let k = store.roots.first(where: { $0.name == m.customer }) { ui.selection = k.id }
                    }
                    let msg = lines.joined(separator: "\n")
                    self.append(msg)
                    let a = NSAlert()
                    a.messageText = "Daten vom Prüfgerät übernommen"
                    a.informativeText = msg + "\n\nVorhandene Kunden und Verteiler werden aktualisiert, nicht doppelt angelegt."
                    a.runModal()
                } catch {
                    self.append("FEHLER beim Einlesen: \(error.localizedDescription)")
                }
            }
        }
    }

    func upload(_ customer: Node) {
        let a = NSAlert()
        a.messageText = "„\(customer.name)“ ins Prüfgerät schreiben?"
        a.informativeText = """
        Im nächsten Schritt werden die Daten zum Gerät übertragen. Alle Datenstrukturen des Gerätes werden gelöscht und durch diese ersetzt.

        „Nur Struktur“: Verteiler, FI und Stromkreise – die Messwerte im Gerät gehen verloren.
        „Mit Messwerten“: die Messwerte aus dem Programm werden mitgeschickt.

        Vorher wird immer eine vollständige Sicherung vom Gerät unter Dokumente/Prüfprotokoll/Transfer abgelegt.
        """
        if let pc = DeviceSync.precheck(customers: [customer]) {
            var extra = ""
            if !pc.added.isEmpty { extra += "\n\nWird in die Geräteliste aufgenommen:\n• " + pc.added.prefix(12).joined(separator: "\n• ") }
            if !pc.warnings.isEmpty {
                extra += "\n\nAchtung – diese Werte kennt das Gerät nicht (es misst evtl. mit falschem Grenzwert):\n• "
                    + pc.warnings.prefix(12).joined(separator: "\n• ")
                if pc.warnings.count > 12 { extra += "\n• … und \(pc.warnings.count - 12) weitere" }
            }
            a.informativeText += extra
        }
        a.alertStyle = .warning
        a.addButton(withTitle: "Nur Struktur")
        a.addButton(withTitle: "Mit Messwerten")
        a.addButton(withTitle: "Abbrechen")
        let r = a.runModal()
        guard r != .alertThirdButtonReturn else { return }
        let withMeasurements = r == .alertSecondButtonReturn
        let p = port
        run(withMeasurements ? "Struktur mit Messwerten ins Gerät schreiben …" : "Struktur ins Gerät schreiben …") { log in
            let r = try DeviceSync.upload(customers: [customer], port: p, withMeasurements: withMeasurements, log: log) { v in
                Task { @MainActor in self.progress = v }
            }
            log("Fertig. Sicherung: \(r.backup.lastPathComponent)")
        }
    }

}

struct DeviceView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UIState
    @ObservedObject var model: DeviceModel
    @Environment(\.dismiss) private var dismiss

    private var connected: Bool { !model.port.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "cable.connector").font(.system(size: 20, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill((connected ? Color.green : Color.gray).gradient))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Prüfgerät").font(.title2.bold())
                    Text(connected ? (model.ident.map { "\($0.type) · Serien-Nr. \($0.serialno)" }
                                      ?? (model.ports.first { $0.path == model.port }.map { DeviceLink.deviceName($0) } ?? "verbunden"))
                                   : "Nicht verbunden – PROFITEST per USB anschließen und einschalten")
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                }
                Spacer()
                Button { model.refresh() } label: { Image(systemName: "arrow.clockwise") }.help("Erneut suchen")
                Button("Fertig") { dismiss() }.keyboardShortcut(.defaultAction)
            }

            HStack(spacing: 12) {
                BigAction(title: "Vom Gerät holen", text: "Alle Messwerte ins Programm übernehmen",
                          icon: "square.and.arrow.down", tint: .green, enabled: connected && !model.busy) {
                    model.download(into: store, ui: ui)
                }
                BigAction(title: "Ins Gerät schreiben", text: customer.map { "Struktur „\($0.name)“ senden" } ?? "Zuerst links einen Kunden wählen",
                          icon: "square.and.arrow.up", tint: .blue, enabled: connected && !model.busy && customer != nil) {
                    if let c = customer { model.upload(c) }
                }
            }

            if model.busy {
                HStack(spacing: 8) {
                    if let p = model.progress { ProgressView(value: p) } else { ProgressView().controlSize(.small) }
                    Text(model.log.last ?? "").font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                }
            }

            DisclosureGroup("Weitere Funktionen") {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Button { model.readIdent() } label: { Label("Geräteinfo", systemImage: "info.circle") }
                        Button { model.setClock() } label: { Label("Uhr stellen", systemImage: "clock") }
                        Button { model.readScreen() } label: { Label("Display ansehen", systemImage: "display") }
                        Button("Licht an") { model.light(true) }
                        Button("Licht aus") { model.light(false) }
                    }
                    .disabled(!connected || model.busy)
                    HStack {
                        Button { model.showLists = true } label: { Label("Auswahllisten …", systemImage: "list.bullet") }
                        Button { model.showSequences = true } label: { Label("Prüfsequenzen …", systemImage: "list.number") }
                        Button("Sequenzen sichern") { model.saveSequences() }.disabled(!connected || model.busy)
                        Button("Transfer-Ordner") {
                            try? FileManager.default.createDirectory(at: DeviceSync.baseDir, withIntermediateDirectories: true)
                            NSWorkspace.shared.open(DeviceSync.baseDir)
                        }
                    }
                    if model.ports.count > 1 {
                        Picker("Schnittstelle", selection: $model.port) {
                            ForEach(model.ports) { p in Text("\(DeviceLink.deviceName(p)) – \(p.path)").tag(p.path) }
                        }
                    }
                    if let i = model.ident {
                        Text("\(i.manufacturer) \(i.type) (\(i.orderno)) · FW \(i.firmware) · kalibriert \(i.calibdate), nächste Kalibrierung \(i.recalibdate)")
                            .font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                }
                .padding(.top, 6)
            }

            DisclosureGroup("Ablauf anzeigen") {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 1) {
                            ForEach(Array(model.log.enumerated()), id: \.offset) { i, l in
                                Text(l).font(.system(size: 11, design: .monospaced)).textSelection(.enabled).id(i)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(height: 150)
                    .onChange(of: model.log.count) { _, n in proxy.scrollTo(n - 1) }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(width: 640)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear {
            model.refresh()
            if let id = ui.pendingUpload, let c = store.node(id) {
                ui.pendingUpload = nil
                if !model.port.isEmpty { DispatchQueue.main.async { model.upload(c) } }
                else { model.append("Kein Prüfgerät gefunden. Gerät anschließen, dann „Ins Gerät schreiben“ drücken.") }
            }
        }
        .sheet(isPresented: $model.showLists) { SelectionListEditor() }
        .sheet(isPresented: $model.showSequences) { SequencesView() }
        .sheet(isPresented: Binding(get: { model.screen != nil }, set: { if !$0 { model.screen = nil } })) {
            if let px = model.screen { ScreenView(pixels: px) }
        }
    }

    private var customer: Node? {
        guard let id = ui.selection else { return nil }
        return (store.ancestors(of: id) + [store.node(id)].compactMap { $0 }).first { $0.kind == .kunde }
    }
}

struct BigAction: View {
    let title: String
    let text: String
    let icon: String
    let tint: Color
    let enabled: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.system(size: 20, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(tint.gradient))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 14, weight: .semibold))
                    Text(text).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(nsColor: .controlBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.primary.opacity(0.08)))
            .contentShape(Rectangle())
            .opacity(enabled ? 1 : 0.45)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

/// Displayinhalt des Prüfgeräts (128 × 128) vergrößert anzeigen und speichern
struct ScreenView: View {
    let pixels: [[Bool]]
    @Environment(\.dismiss) private var dismiss

    var image: NSImage {
        let n = 4
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 128 * n, pixelsHigh: 128 * n, bitsPerSample: 8,
                                   samplesPerPixel: 1, hasAlpha: false, isPlanar: false, colorSpaceName: .deviceWhite,
                                   bytesPerRow: 128 * n, bitsPerPixel: 8)!
        let p = rep.bitmapData!
        for y in 0..<(128 * n) { for x in 0..<(128 * n) { p[y * 128 * n + x] = pixels[y / n][x / n] ? 0 : 255 } }
        let img = NSImage(size: NSSize(width: 128 * n, height: 128 * n)); img.addRepresentation(rep)
        return img
    }

    var body: some View {
        VStack(spacing: 12) {
            Image(nsImage: image).interpolation(.none).border(Color.secondary)
            HStack {
                Button("Als PNG sichern …") {
                    let p = NSSavePanel(); p.allowedContentTypes = [.png]; p.nameFieldStringValue = "Display.png"
                    if p.runModal() == .OK, let u = p.url, let t = image.tiffRepresentation,
                       let png = NSBitmapImageRep(data: t)?.representation(using: .png, properties: [:]) { try? png.write(to: u) }
                }
                Button("Kopieren") {
                    NSPasteboard.general.clearContents(); NSPasteboard.general.writeObjects([image])
                }
                Spacer()
                Button("Schließen") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
    }
}

/// Prüfsequenzen aus den zuletzt geholten Gerätedaten
struct SequencesView: View {
    @Environment(\.dismiss) private var dismiss
    struct Seq: Identifiable { let id = UUID(); let name: String; let steps: [String] }

    var sequences: [Seq] {
        guard let url = SelectionLists.latestDeviceFile(), let doc = try? XMLDocument(contentsOf: url, options: []),
              let seqs = doc.rootElement()?.elements(forName: "SEQUENCES").first else { return [] }
        return seqs.elements(forName: "SEQUENCE").map { s in
            Seq(name: s.attribute(forName: "txt")?.stringValue ?? "", steps: (s.children ?? []).compactMap { $0 as? XMLElement }.map { st in
                let type = st.attribute(forName: "type")?.stringValue ?? ""
                let txt = (st.attribute(forName: "txt")?.stringValue ?? "").replacingOccurrences(of: "  +", with: " ", options: .regularExpression)
                let kind = st.name == "SEQSTEPMEASUREMENT" ? "Messung" : (st.name == "SEQSTEPREPORT" ? type : (st.name ?? ""))
                return "\(kind): \(txt)"
            })
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Prüfsequenzen im Gerät").font(.title2.bold())
                Spacer()
                Button("Fertig") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            let seqs = sequences
            if seqs.isEmpty { Text("Keine Sequenzen in den letzten Gerätedaten gefunden.").foregroundStyle(.secondary) }
            List {
                ForEach(seqs) { s in
                    Section(s.name) {
                        ForEach(Array(s.steps.enumerated()), id: \.offset) { i, st in
                            Text("\(i + 1). \(st)").font(.system(size: 12))
                        }
                    }
                }
            }
            Text("Die Sequenzen bleiben beim Senden der Struktur im Gerät erhalten.").font(.caption).foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(width: 620, height: 520)
    }
}
