import SwiftUI
import AppKit
import PDFKit
import UniformTypeIdentifiers

/// Verteiler aus Foto oder Schaltplan erfassen: Datei wählen → erkennen → Vorschlag prüfen → übernehmen
struct PlanImportSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let verteilerID: UUID

    enum Engine: String, CaseIterable, Identifiable {
        case mac = "mac", ollama = "ollama", claude = "claude"
        var id: String { rawValue }
        var label: String {
            switch self {
            case .mac: return "Mac (kostenlos, offline)"
            case .ollama: return "Lokales KI-Modell (kostenlos, Ollama)"
            case .claude: return "Claude (genauer, kostet pro Foto)"
            }
        }
    }

    @AppStorage("plan.engine2") private var engineRaw = Engine.mac.rawValue
    final class Model: ObservableObject {
        @Published var fileURL: URL?
        @Published var preview: NSImage?
        @Published var hint = ""
        @Published var busy = false
        @Published var error: String?
        @Published var proposal: PlanProposal?
        @Published var mode: Store.PlanMode = .add
        @Published var dropTarget = false
    }
    @StateObject private var m = Model()

    private var engine: Engine { Engine(rawValue: engineRaw) ?? .mac }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Image(systemName: "doc.viewfinder").foregroundStyle(.teal)
                Text("Verteiler aus Foto oder Schaltplan").font(.system(size: 15, weight: .semibold))
                Spacer()
                Button("Abbrechen") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            .padding(16)
            Divider()
            HSplitView {
                source.frame(minWidth: 300, idealWidth: 360, maxWidth: 480)
                result.frame(minWidth: 620)
            }
            Divider()
            footer.padding(12)
        }
        .frame(minWidth: 1000, minHeight: 640)
    }

    // MARK: linke Seite: Datei und Erkennung

    private var source: some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(m.dropTarget ? Color.accentColor : Color.primary.opacity(0.15), style: StrokeStyle(lineWidth: 1.5, dash: [6]))
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color(nsColor: .textBackgroundColor)))
                if let preview = m.preview {
                    Image(nsImage: preview).resizable().scaledToFit().padding(6)
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "photo.on.rectangle.angled").font(.system(size: 32)).foregroundStyle(.secondary)
                        Text("Foto vom Verteiler oder Schaltplan (Bild/PDF) hierher ziehen").multilineTextAlignment(.center)
                            .font(.system(size: 12)).foregroundStyle(.secondary)
                    }.padding()
                }
            }
            .frame(minHeight: 260)
            .onDrop(of: [.fileURL], isTargeted: $m.dropTarget) { items in
                items.first?.loadObject(ofClass: URL.self) { url, _ in
                    if let url { DispatchQueue.main.async { load(url) } }
                }
                return true
            }

            HStack {
                Button { choose() } label: { Label("Datei wählen …", systemImage: "folder") }
                Button { pasteImage() } label: { Label("Einfügen", systemImage: "doc.on.clipboard") }
                    .help("Bild aus der Zwischenablage, z. B. von iPhone-Kamera über „Von iPhone einfügen“")
            }
            .controlSize(.small)
            if let url = m.fileURL { Text(url.lastPathComponent).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1) }

            Picker("Erkennung", selection: $engineRaw) {
                ForEach(Engine.allCases) { Text($0.label).tag($0.rawValue) }
            }
            .pickerStyle(.radioGroup)
            .font(.system(size: 12))

            if engine == .mac {
                Text("Liest gedruckte Aufdrucke (B16, 40A 30mA) und Beschriftungen. FI-Typ-Symbole erkennt sie nicht.")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
            if engine == .ollama {
                Text("Liest das ganze Foto wie Claude, aber auf dem Mac. Einrichtung: Einstellungen › Erkennung.")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
                TextField("Zusatzinfo, z. B. „alle Stromkreise NYM-J 3×1,5“", text: $m.hint, axis: .vertical)
                    .lineLimit(2...3).font(.system(size: 12))
            }
            if engine == .claude {
                TextField("Zusatzinfo, z. B. „alle Stromkreise NYM-J 3×1,5 außer Herd“", text: $m.hint, axis: .vertical)
                    .lineLimit(2...3).font(.system(size: 12))
                if PlanKeychain.load().isEmpty {
                    Label("Kein API-Schlüssel hinterlegt: Einstellungen › Erkennung", systemImage: "key")
                        .font(.system(size: 11)).foregroundStyle(.orange)
                }
            }

            Button { Task { await recognize() } } label: {
                HStack { if m.busy { ProgressView().controlSize(.small) }; Text(m.busy ? "Erkenne …" : "Erkennen") }
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent).controlSize(.large)
            .disabled(m.fileURL == nil && m.preview == nil || m.busy)

            if let err = m.error { Text(err).font(.system(size: 12)).foregroundStyle(.red).textSelection(.enabled) }
            Spacer()
        }
        .padding(16)
    }

    // MARK: rechte Seite: Vorschlag

    @ViewBuilder private var result: some View {
        if let binding = Binding($m.proposal) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if !binding.wrappedValue.hinweise.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(binding.wrappedValue.hinweise, id: \.self) { h in
                                Label(h, systemImage: "exclamationmark.triangle").font(.system(size: 12)).foregroundStyle(.orange)
                            }
                        }
                    }
                    feedSection(binding.zuleitung)
                    rcdSection(binding)
                    circuitSection(binding)
                }
                .padding(16)
            }
        } else {
            VStack(spacing: 8) {
                Image(systemName: "list.bullet.rectangle").font(.system(size: 30)).foregroundStyle(.secondary)
                Text("Hier erscheint der Vorschlag zum Prüfen.\nErst nach „Übernehmen“ wird etwas in den Verteiler geschrieben.")
                    .multilineTextAlignment(.center).font(.system(size: 12)).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func feedSection(_ z: Binding<ProposedFeed>) -> some View {
        Card(title: "1  Zuleitung", icon: "arrow.down.to.line", tint: .blue) {
            Toggle("Zuleitung übernehmen", isOn: z.vorhanden).font(.system(size: 12))
            if z.wrappedValue.vorhanden {
                Grid(alignment: .leading, horizontalSpacing: 6, verticalSpacing: 4) {
                    GridRow { head("Leitung"); head("Adern"); head("mm²"); head("PE mm²"); head("Vorsicherung"); head("In A") }
                    GridRow {
                        ComboField(text: z.leitung, options: Catalog.leitungsarten, unit: "").frame(width: 120)
                        ComboField(text: z.adern, options: Catalog.adern, unit: "").frame(width: 56)
                        ComboField(text: z.querschnitt, options: Catalog.querschnitte, unit: "").frame(width: 64)
                        ComboField(text: z.pe, options: Catalog.querschnitte, unit: "").frame(width: 64)
                        ComboField(text: z.char, options: Catalog.charakteristik, unit: "").frame(width: 130)
                        ComboField(text: z.inenn, options: Catalog.nennstrom, unit: "").frame(width: 60)
                    }
                }
            }
        }
    }

    private func rcdSection(_ p: Binding<PlanProposal>) -> some View {
        Card(title: "2  FI-Schalter (\(p.wrappedValue.rcds.count))", icon: "bolt.shield", tint: .purple) {
            Grid(alignment: .leading, horizontalSpacing: 6, verticalSpacing: 4) {
                GridRow { head(""); head("Bezeichnung"); head("Typ"); head("IΔN mA"); head("In A"); head("Art"); head("") }
                ForEach(p.rcds) { $r in
                    GridRow {
                        Toggle("", isOn: $r.uebernehmen).labelsHidden()
                        ComboField(text: $r.bezeichnung, options: [], unit: "").frame(minWidth: 140)
                        ComboField(text: $r.typ, options: Catalog.rcdTyp, unit: "").frame(width: 60)
                        ComboField(text: $r.idn, options: Catalog.rcdIdn, unit: "").frame(width: 64)
                        ComboField(text: $r.inenn, options: Catalog.rcdIn, unit: "").frame(width: 56)
                        ComboField(text: $r.art, options: Catalog.rcdArt, unit: "").frame(width: 110)
                        flag(r.unsicher)
                    }
                    .opacity(r.uebernehmen ? 1 : 0.45)
                }
            }
            Button { p.wrappedValue.rcds.append(ProposedRCD(typ: "A", idn: "30", inenn: "40", art: "RCD", pole: "4")) } label: {
                Label("FI hinzufügen", systemImage: "plus") }.controlSize(.small)
        }
    }

    private func circuitSection(_ p: Binding<PlanProposal>) -> some View {
        let rcds = p.wrappedValue.rcds
        return Card(title: "3  Stromkreise (\(p.wrappedValue.stromkreise.count))", icon: "bolt", tint: .teal) {
            Grid(alignment: .leading, horizontalSpacing: 5, verticalSpacing: 4) {
                GridRow { head(""); head("Nr."); head("Bezeichnung"); head("LS"); head("In A"); head("Leitung"); head("Adern"); head("mm²"); head("hinter FI"); head("") }
                ForEach(p.stromkreise) { $c in
                    GridRow {
                        Toggle("", isOn: $c.uebernehmen).labelsHidden()
                        ComboField(text: $c.nr, options: [], unit: "").frame(width: 40)
                        ComboField(text: $c.bezeichnung, options: [], unit: "").frame(minWidth: 130)
                        ComboField(text: $c.char, options: Catalog.charakteristik, unit: "").frame(width: 70)
                        ComboField(text: $c.inenn, options: Catalog.nennstrom, unit: "").frame(width: 54)
                        ComboField(text: $c.leitung, options: Catalog.leitungsarten, unit: "").frame(width: 84)
                        ComboField(text: $c.adern, options: Catalog.adern, unit: "").frame(width: 46)
                        ComboField(text: $c.querschnitt, options: Catalog.querschnitte, unit: "").frame(width: 54)
                        Picker("", selection: $c.fi) {
                            Text("—").tag(-1)
                            ForEach(Array(rcds.enumerated()), id: \.offset) { i, r in
                                Text(r.bezeichnung.isEmpty ? "FI \(i + 1)" : r.bezeichnung).tag(i)
                            }
                        }
                        .labelsHidden().frame(width: 110)
                        flag(c.unsicher)
                    }
                    .opacity(c.uebernehmen ? 1 : 0.45)
                }
            }
            HStack {
                Button { p.wrappedValue.stromkreise.append(ProposedCircuit(nr: "\(p.wrappedValue.stromkreise.count + 1)", char: "B/L", inenn: "16")) } label: {
                    Label("Stromkreis hinzufügen", systemImage: "plus") }
                Menu("Für alle setzen") {
                    Button("Leitung NYM-J 3×1,5") { setAll(p) { $0.leitung = "NYM-J"; $0.adern = "3"; $0.querschnitt = "1,5" } }
                    Button("Leitung NYM-J 3×2,5") { setAll(p) { $0.leitung = "NYM-J"; $0.adern = "3"; $0.querschnitt = "2,5" } }
                    Button("Leitung NYM-J 5×2,5") { setAll(p) { $0.leitung = "NYM-J"; $0.adern = "5"; $0.querschnitt = "2,5" } }
                    Divider()
                    Button("Nummern neu vergeben (1, 2, 3 …)") {
                        for i in p.wrappedValue.stromkreise.indices { p.wrappedValue.stromkreise[i].nr = "\(i + 1)" }
                    }
                }
                .fixedSize()
                Text("„Für alle“ füllt nur leere Leitungsfelder.").font(.system(size: 11)).foregroundStyle(.secondary)
            }
            .controlSize(.small)
        }
    }

    private func setAll(_ p: Binding<PlanProposal>, _ f: (inout ProposedCircuit) -> Void) {
        for i in p.wrappedValue.stromkreise.indices where p.wrappedValue.stromkreise[i].leitung.isEmpty
            && p.wrappedValue.stromkreise[i].querschnitt.isEmpty {
            f(&p.wrappedValue.stromkreise[i])
        }
    }

    private var footer: some View {
        HStack {
            Picker("", selection: $m.mode) { ForEach(Store.PlanMode.allCases) { Text($0.rawValue).tag($0) } }
                .labelsHidden().fixedSize()
            Text("Gelb markierte Werte sind unsicher erkannt.").font(.system(size: 11)).foregroundStyle(.secondary)
            Spacer()
            Button("Übernehmen") {
                if let p = m.proposal { store.apply(p, to: verteilerID, mode: m.mode) }
                dismiss()
            }
            .buttonStyle(.borderedProminent)
            .disabled(m.proposal?.isEmpty ?? true)
            .keyboardShortcut(.defaultAction)
        }
    }

    private func head(_ s: String) -> some View { Text(s).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary) }

    @ViewBuilder private func flag(_ unsure: Bool) -> some View {
        if unsure { Image(systemName: "questionmark.circle.fill").foregroundStyle(.yellow).help("unsicher erkannt – bitte prüfen") }
        else { Color.clear.frame(width: 14, height: 1) }
    }

    // MARK: Datei laden und erkennen

    private func choose() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.image, .pdf]
        if p.runModal() == .OK, let u = p.url { load(u) }
    }

    private func load(_ url: URL) {
        m.error = nil
        m.fileURL = url
        if url.pathExtension.lowercased() == "pdf", let doc = PDFDocument(url: url), let page = doc.page(at: 0) {
            m.preview = page.thumbnail(of: NSSize(width: 900, height: 900), for: .mediaBox)
        } else {
            m.preview = NSImage(contentsOf: url)
            if m.preview == nil { m.error = "Datei kann nicht gelesen werden." }
        }
    }

    private func pasteImage() {
        if let img = NSImage(pasteboard: NSPasteboard.general) { m.preview = img; m.fileURL = nil; m.error = nil }
        else { m.error = "In der Zwischenablage ist kein Bild." }
    }

    private func recognize() async {
        m.busy = true; m.error = nil
        defer { m.busy = false }
        let isPDF = m.fileURL?.pathExtension.lowercased() == "pdf"
        do {
            switch engine {
            case .claude:
                let key = PlanKeychain.load()
                guard !key.isEmpty else { m.error = "Bitte zuerst in den Einstellungen (Erkennung) einen Claude-API-Schlüssel hinterlegen."; return }
                if isPDF, let url = m.fileURL, let data = try? Data(contentsOf: url), data.count < 25_000_000 {
                    m.proposal = try await PlanAI.recognize(jpeg: nil, pdf: data, apiKey: key, extra: m.hint)
                } else if let img = m.preview, let jpg = PlanSource.jpeg(img) {
                    m.proposal = try await PlanAI.recognize(jpeg: jpg, pdf: nil, apiKey: key, extra: m.hint)
                } else { m.error = "Datei kann nicht gelesen werden." }
            case .mac:
                var images: [CGImage] = []
                if isPDF, let url = m.fileURL, let doc = PDFDocument(url: url) { images = PlanSource.pdfPages(doc) }
                else if let cg = m.preview?.cgImage(forProposedRect: nil, context: nil, hints: nil) { images = [cg] }
                let pages = try await Task.detached { try images.map { try PlanOCR.words(in: $0) } }.value
                let p = PlanOCR.proposal(from: pages)
                if p.isEmpty { m.error = "Keine Geräteaufdrucke (z. B. B16, 40A 30mA) gefunden. Näher fotografieren oder das lokale KI-Modell verwenden." }
                m.proposal = p
            case .ollama:
                var img = m.preview
                if isPDF, let url = m.fileURL, let doc = PDFDocument(url: url), let first = PlanSource.pdfPages(doc, maxPages: 1).first {
                    img = NSImage(cgImage: first, size: .zero)
                }
                guard let img, let jpg = PlanSource.jpeg(img, maxEdge: 1800) else { m.error = "Datei kann nicht gelesen werden."; return }
                m.proposal = try await PlanOllama.recognize(jpeg: jpg, extra: m.hint)
            }
        } catch {
            m.error = error.localizedDescription
        }
    }
}

final class PlanImportToggle: ObservableObject { @Published var show = false }

/// Einstellungen für die Erkennung
struct PlanSettingsSection: View {
    final class KeyBox: ObservableObject { @Published var key = PlanKeychain.load() }
    @StateObject private var box = KeyBox()
    @AppStorage("plan.model") private var model = ""
    @AppStorage("plan.ollamaModel") private var ollamaModel = ""

    var body: some View {
        Section("Erkennung: lokales KI-Modell (kostenlos)") {
            TextField("Ollama-Modell", text: $ollamaModel, prompt: Text(PlanOllama.model))
            Text("Einmalig einrichten: „brew install ollama“, dann im Terminal „ollama pull qwen3-vl:8b“ (ca. 6 GB). Die App startet Ollama nur beim Erkennen und beendet es mit der App; kein Autostart nötig. Ohne Internet und ohne Kosten.")
                .font(.system(size: 11)).foregroundStyle(.secondary)
        }
        Section("Erkennung: Claude (optional, kostenpflichtig)") {
            SecureField("Claude-API-Schlüssel (sk-ant-…)", text: $box.key)
                .onChange(of: box.key) { _, v in PlanKeychain.save(v) }
            TextField("Modell", text: $model, prompt: Text("claude-opus-5-5"))
            Text("Der Schlüssel liegt im Schlüsselbund des Mac. Fotos werden nur beim Erkennen mit Claude an Anthropic gesendet; die Mac-Texterkennung arbeitet offline.")
                .font(.system(size: 11)).foregroundStyle(.secondary)
        }
    }
}
