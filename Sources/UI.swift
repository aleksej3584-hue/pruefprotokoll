import SwiftUI
import AppKit

// MARK: - Farben und Bausteine

extension Color {
    /// Markenfarbe: Elektro-Blau
    static let brand = Color(red: 0.06, green: 0.45, blue: 0.98)
    static let brandDeep = Color(red: 0.04, green: 0.13, blue: 0.32)
}

extension NodeKind {
    var tint: Color {
        switch self {
        case .kunde: return .blue
        case .gebaeude: return .indigo
        case .verteiler: return .orange
        case .rcd: return .purple
        case .stromkreis: return .teal
        case .betriebsmittel: return .brown
        case .objekt: return .gray
        }
    }
}

extension Status {
    var color: Color {
        switch self { case .ok: return .green; case .fail: return .red; case .open: return .secondary }
    }
    var label: String {
        switch self { case .ok: return "in Ordnung"; case .fail: return "Mängel"; case .open: return "nicht geprüft" }
    }
}

/// Farbiges Symbol in abgerundetem Quadrat
struct KindIcon: View {
    let kind: NodeKind
    var size: CGFloat = 22
    var body: some View {
        Image(systemName: kind.icon)
            .font(.system(size: size * 0.55, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous).fill(kind.tint))
    }
}

struct StatusIcon: View {
    let status: Status
    var body: some View {
        switch status {
        case .ok: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .fail: Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.red)
        case .open: Image(systemName: "circle.dashed").foregroundStyle(.secondary)
        }
    }
}

struct StatusBadge: View {
    let status: Status
    var body: some View {
        HStack(spacing: 4) {
            StatusIcon(status: status)
            Text(status.label)
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(status == .open ? Color.secondary : status.color)
    }
}

/// Karte mit Überschrift
struct Card<Content: View>: View {
    let title: String
    var icon: String? = nil
    var tint: Color = .brand
    @ViewBuilder let content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon).font(.system(size: 12, weight: .semibold)).foregroundStyle(tint) }
                Text(title).font(.system(size: 13, weight: .semibold))
            }
            .padding(.leading, 2)
            VStack(alignment: .leading, spacing: 10) { content() }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(nsColor: .controlBackgroundColor))
                    .shadow(color: .black.opacity(0.06), radius: 3, y: 1))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color(nsColor: .separatorColor).opacity(0.6), lineWidth: 0.5))
        }
    }
}

/// Eingabefeld mit Auswahlliste (frei editierbar)
struct ComboField: View {
    @Binding var text: String
    let options: [String]
    let unit: String

    var body: some View {
        HStack(spacing: 4) {
            TextField("", text: $text).textFieldStyle(.roundedBorder)
            if !unit.isEmpty { Text(unit).foregroundStyle(.secondary).font(.system(size: 12)).frame(minWidth: 18, alignment: .leading) }
            if !options.isEmpty {
                Menu {
                    ForEach(options, id: \.self) { o in Button(o) { text = o } }
                } label: { Image(systemName: "chevron.up.chevron.down").font(.system(size: 10)) }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .foregroundStyle(.secondary)
            }
        }
    }
}

/// Zwei Spalten mit Bezeichnung und Eingabefeld
struct FieldGrid: View {
    @EnvironmentObject var store: Store
    let id: UUID
    let fields: [FieldDef]

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
            ForEach(Array(stride(from: 0, to: fields.count, by: 2)), id: \.self) { i in
                GridRow {
                    cell(fields[i])
                    if i + 1 < fields.count { cell(fields[i + 1]) } else { Color.clear.gridCellColumns(2) }
                }
            }
        }
    }

    @ViewBuilder private func cell(_ f: FieldDef) -> some View {
        Text(f.label).font(.system(size: 12)).foregroundStyle(.secondary)
            .frame(width: 140, alignment: .trailing)
        if f.options == ["i.O.", "n.i.O."] {
            Picker("", selection: Binding(get: { store.node(id)?.props[f.key] ?? "" },
                                          set: { v in store.update(id) { $0.props[f.key] = v.isEmpty ? nil : v } })) {
                Text("–").tag(""); Text("i.O.").tag("i.O."); Text("n.i.O.").tag("n.i.O.")
            }
            .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 220, alignment: .leading)
        } else {
        ComboField(text: Binding(get: { store.node(id)?.props[f.key] ?? "" },
                                 set: { v in store.update(id) { $0.props[f.key] = v } }),
                   options: f.options, unit: f.unit)
            .frame(minWidth: 160)
        }
    }
}

/// Alte Tabellenbausteine (werden in Checklisten und Gerätemessungen weiter verwendet)
struct GridHeader: View {
    let left: String
    let right: String
    var body: some View {
        HStack(spacing: 0) {
            Text(left).frame(width: 240, alignment: .leading).padding(.horizontal, 10)
            Text(right).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 10)
        }
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(.secondary)
        .frame(height: 26)
        .overlay(alignment: .bottom) { Divider() }
    }
}

struct PropertyRow<Content: View>: View {
    let label: String
    let index: Int
    @ViewBuilder let content: () -> Content
    var body: some View {
        HStack(spacing: 0) {
            Text(label).frame(width: 240, alignment: .leading).padding(.horizontal, 10)
            content().frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 10)
        }
        .font(.system(size: 12))
        .frame(minHeight: 28)
        .background(index % 2 == 0 ? Color.clear : Color.primary.opacity(0.03))
    }
}

func dynamicFields(_ node: Node) -> [FieldDef] {
    let skip: Set<String> = ["etc.tag", "etc.order", "etc.dbno", "etc.id", "etc.txt", "etc.root", "etc.rootattrs", "etc.header",
                             "etc.dbattrs", "etc.footer", "etc.synthetic"]
    let order = (node.props["etc.order"] ?? "").split(separator: ",").map { "etc." + $0 }
    let keys = order.filter { node.props[$0] != nil && !skip.contains($0) }
    return [FieldDef(key: "etc.tag", label: "Objektart (ETC)")] + keys.map { k in
        let a = String(k.dropFirst(4))
        return FieldDef(key: k, label: ETCFormat.labels[a] ?? a)
    }
}

// MARK: - Hauptfenster

struct MainView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UIState

    var body: some View {
        NavigationSplitView {
            Sidebar()
                .navigationSplitViewColumnWidth(min: 240, ideal: 290, max: 420)
        } detail: {
            if let id = ui.selection, let node = store.node(id) {
                NodeDetail(node: node)
            } else {
                WelcomeView()
            }
        }
        .searchable(text: $ui.search, placement: .sidebar, prompt: "Suchen")
        .toolbar { MainToolbar() }
        .confirmationDialog(deleteTitle, isPresented: $ui.confirmDelete) {
            Button("Löschen", role: .destructive) {
                guard let id = ui.selection else { return }
                ui.selection = store.ancestors(of: id).last?.id
                store.delete(id)
            }
        } message: {
            Text("Alle darunterliegenden Einträge werden ebenfalls gelöscht.")
        }
    }

    private var deleteTitle: String {
        "„\(ui.selection.flatMap { store.node($0)?.name } ?? "")“ wirklich löschen?"
    }
}

struct Sidebar: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UIState

    var body: some View {
        List(selection: $ui.selection) {
            Section("Kunden") {
                OutlineGroup(filterTree(store.roots, ui.search), children: \.outlineChildren) { node in
                    SidebarRow(node: node)
                        .tag(node.id)
                        .contextMenu { NodeMenu(node: node) }
                }
            }
        }
        .listStyle(.sidebar)
        .overlay {
            if store.roots.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "tray").font(.largeTitle).foregroundStyle(.tertiary)
                    Text("Noch keine Kunden").foregroundStyle(.secondary)
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            HStack {
                Button { ui.selection = store.add(.kunde, to: nil) } label: {
                    Label("Neuer Kunde", systemImage: "plus.circle.fill")
                }
                .buttonStyle(.borderless)
                Spacer()
                DeviceStatusDot()
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(.bar)
        }
    }
}

struct DeviceStatusDot: View {
    var body: some View {
        let port = DeviceLink.ports().first { $0.isGossen }
        HStack(spacing: 5) {
            Circle().fill(port == nil ? Color.secondary.opacity(0.5) : Color.green).frame(width: 7, height: 7)
            Text(port == nil ? "kein Prüfgerät" : "Prüfgerät bereit").font(.system(size: 11)).foregroundStyle(.secondary)
        }
    }
}

struct SidebarRow: View {
    let node: Node
    var body: some View {
        HStack(spacing: 8) {
            KindIcon(kind: node.kind, size: 20)
            VStack(alignment: .leading, spacing: 0) {
                Text(node.name.isEmpty ? (ETCFormat.tagTitles[node.props["etc.tag"] ?? ""] ?? node.kind.title) : node.name)
                    .fontWeight(node.kind == .kunde ? .semibold : .regular)
                    .lineLimit(1)
                if let sub = subtitle { Text(sub).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1) }
            }
            Spacer()
            if node.kind == .stromkreis || node.kind == .rcd {
                StatusIcon(status: Eval.status(of: node)).font(.system(size: 11))
            } else if node.allNodes.contains(where: { $0.kind == .stromkreis || $0.kind == .rcd }) {
                StatusIcon(status: Eval.subtreeStatus(node)).font(.system(size: 11))
            }
        }
        .padding(.vertical, 1)
    }

    private var subtitle: String? {
        let p = node.props
        if node.isContainer {
            let all = node.allNodes
            return "\(all.filter { $0.kind == .rcd }.count) FI · \(all.filter { $0.kind == .stromkreis }.count - (node.kind == .stromkreis ? 1 : 0)) Stromkreise"
        }
        switch node.kind {
        case .stromkreis:
            let s = "\(p["char"] ?? "")\(p["inenn"] ?? "") A · \(p["leitung"] ?? "") \(p["adern"] ?? "")×\(p["querschnitt"] ?? "")"
            return s.trimmingCharacters(in: .whitespaces)
        case .rcd: return "Typ \(p["typ"] ?? "") · \(p["idn"] ?? "") mA"
        case .kunde:
            let o = [p["ort"], p["datum"]].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
            return o.isEmpty ? nil : o
        case .betriebsmittel: return p["typ"]
        default: return nil
        }
    }
}

struct NodeMenu: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UIState
    let node: Node

    var body: some View {
        ForEach(node.kind.childKinds) { k in
            Button("Neu: \(k.title)") { ui.selection = store.add(k, to: node.id) }
        }
        if node.kind == .kunde {
            Divider()
            Button("Prüfprotokoll als PDF …") { exportPDF(node) }
            Button("Barcodeliste als PDF …") { exportBarcodes(node) }
            Button("Messwerte als CSV (Excel) …") { exportCSV(node) }
        }
        if node.allNodes.contains(where: { $0.kind == .stromkreis || $0.kind == .rcd }) {
            Divider()
            Button("Besichtigung/Erprobung überall i.O. setzen") { store.markAllInspected(node.id) }
            Button("Messwerte aus Gerätedaten neu übernehmen") { store.refillFromDevice(node.id) }
        }
        Divider()
        Button("Duplizieren") { ui.selection = store.duplicate(node.id, clearMeasurements: false) }
        Button("Duplizieren ohne Messwerte (neue Prüfung)") { ui.selection = store.duplicate(node.id, clearMeasurements: true) }
        Divider()
        Button("Löschen …", role: .destructive) { ui.selection = node.id; ui.confirmDelete = true }
    }
}

struct MainToolbar: ToolbarContent {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UIState

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .navigation) {
            Button { ui.back { store.node($0) != nil } } label: { Label("Zurück", systemImage: "chevron.left") }
                .disabled(ui.selection == nil)
                .help("Zurück (⌘[)")
            Button { ui.selection = nil } label: { Label("Startseite", systemImage: "house") }
                .help("Startseite (⌘0)")
        }
        ToolbarItemGroup(placement: .primaryAction) {
            Menu {
                Button("Kunde") { ui.selection = store.add(.kunde, to: nil) }
                if !childKinds.isEmpty { Divider() }
                ForEach(childKinds) { k in
                    Button(k.title) { if let id = ui.selection { ui.selection = store.add(k, to: id) } }
                }
            } label: { Label("Neu", systemImage: "plus") }
            .help("Neuen Kunden oder ein Unterobjekt anlegen")

            Button { ui.showDevice = true } label: { Label("Prüfgerät", systemImage: "cable.connector") }
                .help("Daten mit dem PROFITEST austauschen")

            Button { if let c = customer { exportPDF(c) } } label: { Label("Protokoll", systemImage: "doc.richtext") }
                .disabled(customer == nil)
                .help("Prüfprotokoll als PDF erstellen")

            Menu {
                Button("ETC-Datei importieren …") { importETC(store, ui) }
                Button("ETC-Datei exportieren …") { if let c = customer { exportETC([c]) } }.disabled(customer == nil)
                Divider()
                Button("Barcodeliste als PDF …") { if let c = customer { exportBarcodes(c) } }.disabled(customer == nil)
                Button("Messwerte als CSV (Excel) …") { if let c = customer { exportCSV(c) } }.disabled(customer == nil)
                Button("Kompaktes Protokoll als PDF …") { if let c = customer { exportCompactPDF(c) } }.disabled(customer == nil)
                Divider()
                Button("Duplizieren") { if let id = ui.selection { ui.selection = store.duplicate(id, clearMeasurements: false) } }
                    .disabled(ui.selection == nil)
                Button("Duplizieren ohne Messwerte") { if let id = ui.selection { ui.selection = store.duplicate(id, clearMeasurements: true) } }
                    .disabled(ui.selection == nil)
                Divider()
                Button("Löschen …", role: .destructive) { ui.confirmDelete = true }.disabled(ui.selection == nil)
            } label: { Label("Mehr", systemImage: "ellipsis.circle") }
        }
    }

    private var childKinds: [NodeKind] { ui.selection.flatMap { store.node($0)?.kind.childKinds } ?? [] }

    @MainActor private var customer: Node? {
        guard let id = ui.selection else { return nil }
        return (store.ancestors(of: id) + [store.node(id)].compactMap { $0 }).first { $0.kind == .kunde }
    }
}

// MARK: - Startseite

struct WelcomeView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UIState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                hero
                HStack(spacing: 16) {
                    ActionTile(title: "Daten vom Prüfgerät holen", text: "PROFITEST per USB anschließen und Messwerte übernehmen",
                               icon: "cable.connector", tint: .green) { ui.showDevice = true }
                    ActionTile(title: "Neuen Kunden anlegen", text: "Kunde, Verteiler und Stromkreise von Hand erfassen",
                               icon: "person.badge.plus", tint: .blue) { ui.selection = store.add(.kunde, to: nil) }
                    ActionTile(title: "ETC-Datei öffnen", text: "Struktur oder Gerätedaten aus ETC importieren",
                               icon: "square.and.arrow.down", tint: .orange) { importETC(store, ui) }
                }
                let customers = store.roots.filter { $0.kind == .kunde }
                if !customers.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Kunden").font(.headline)
                        ForEach(customers.reversed()) { c in
                            Button { ui.selection = c.id } label: {
                                HStack(spacing: 10) {
                                    KindIcon(kind: .kunde, size: 28)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(c.name).font(.system(size: 13, weight: .medium))
                                        Text("\(c.allNodes.filter { $0.kind == .stromkreis }.count) Stromkreise · \(c.props["datum"] ?? "")")
                                            .font(.system(size: 11)).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    StatusBadge(status: Eval.subtreeStatus(c))
                                    Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                                }
                                .padding(10)
                                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(nsColor: .controlBackgroundColor)))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.horizontal, 36).padding(.vertical, 28)
            .frame(maxWidth: 1000, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }
}

extension WelcomeView {
    private var greeting: String {
        let h = Calendar.current.component(.hour, from: Date())
        return h < 11 ? "Guten Morgen" : (h < 18 ? "Guten Tag" : "Guten Abend")
    }

    var hero: some View {
        let all = store.roots.flatMap { $0.allNodes }
        let items = all.filter { $0.kind == .stromkreis || $0.kind == .rcd }
        let fails = items.filter { Eval.status(of: $0) == .fail }.count
        let port = DeviceLink.ports().first { $0.isGossen }
        return VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .center, spacing: 18) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 60, height: 60)
                    .shadow(color: .black.opacity(0.3), radius: 8, y: 3)
                VStack(alignment: .leading, spacing: 4) {
                    Text(greeting).font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.7))
                    Text("Prüfprotokoll").font(.system(size: 30, weight: .bold)).foregroundStyle(.white)
                    Text("Anlagen prüfen und dokumentieren nach DIN VDE 0100-600 – mit dem PROFITEST.")
                        .font(.system(size: 13)).foregroundStyle(.white.opacity(0.75))
                }
                Spacer()
                HStack(spacing: 6) {
                    Circle().fill(port == nil ? Color.white.opacity(0.4) : Color.green).frame(width: 8, height: 8)
                    Text(port == nil ? "Prüfgerät nicht angeschlossen" : "Prüfgerät bereit")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.85))
                }
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(Capsule().fill(.white.opacity(0.12)))
            }
            HStack(spacing: 12) {
                heroStat("\(store.roots.filter { $0.kind == .kunde }.count)", "Kunden")
                heroStat("\(all.filter { $0.isContainer }.count)", "Verteiler")
                heroStat("\(all.filter { $0.kind == .stromkreis }.count)", "Stromkreise")
                heroStat("\(all.flatMap { $0.records }.filter { $0.name == "MEASUREMENT" }.count)", "Messungen")
                heroStat("\(fails)", "Mängel", alert: fails > 0)
            }
        }
        .padding(24)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(LinearGradient(colors: [Color.brandDeep, Color(red: 0.05, green: 0.25, blue: 0.62)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .shadow(color: Color.brand.opacity(0.25), radius: 16, y: 6)
        )
    }

    private func heroStat(_ v: String, _ l: String, alert: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(v).font(.system(size: 24, weight: .bold, design: .rounded)).monospacedDigit()
                .foregroundStyle(alert ? Color(red: 1, green: 0.45, blue: 0.45) : .white)
            Text(l).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.65))
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.08)))
    }
}

struct Chip: View {
    let text: String
    let icon: String
    let tint: Color
    var body: some View {
        Label(text, systemImage: icon)
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
    }
}

struct ActionTile: View {
    let title: String
    let text: String
    let icon: String
    let tint: Color
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: icon).font(.system(size: 18, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(tint))
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(text).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 120, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(nsColor: .controlBackgroundColor))
                .shadow(color: .black.opacity(0.06), radius: 4, y: 2))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color(nsColor: .separatorColor).opacity(0.6), lineWidth: 0.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverLift()
    }
}

// MARK: - Detailansicht

struct NodeDetail: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UIState
    let node: Node

    private var tabs: [(Int, String, String)] {
        var t: [(Int, String, String)] = []
        if node.isContainer {
            t.append((3, "FI / LS / Zuleitung", "square.grid.3x3"))
            t.append((4, "Messwerte", "gauge.with.dots.needle.50percent"))
            t.append((5, "Verteiler-Prüfung", "doc.text.magnifyingglass"))
        }
        t.append((0, "Angaben", "square.and.pencil"))
        if hasMeas { t.append((1, node.isContainer ? "Messwerte Zuleitung" : "Messwerte", "gauge.with.dots.needle.50percent")) }
        else { t.append((1, "Übersicht", "chart.bar")) }
        if node.kind == .kunde { t.append((2, "Besichtigung & Erprobung", "checklist")) }
        return t
    }
    private var allFields: [FieldDef] { node.kind == .objekt ? dynamicFields(node) : node.kind.fields }
    private var hasMeas: Bool { allFields.contains { $0.measurement } }

    var body: some View {
        let tab = tabs.contains { $0.0 == ui.tab } ? ui.tab : tabs[0].0
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                Picker("", selection: Binding(get: { tab }, set: { ui.tab = $0 })) {
                    ForEach(tabs, id: \.0) { Text($0.1).tag($0.0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()

                if node.kind == .kunde || node.kind == .gebaeude { verteilerCards }
                switch tab {
                case 0: details
                case 3: StructureEditor(verteilerID: node.id)
                case 4: MeasureTable(verteilerID: node.id)
                case 5: VerteilerPruefungView(id: node.id)
                case 2: VStack(spacing: 12) { ChecklistPane(id: node.id); RemarksPane(id: node.id) }.padding(.horizontal, -16)
                default: if hasMeas { measurements } else { overview }
                }
            }
            .padding(.horizontal, 32).padding(.vertical, 24)
            .frame(maxWidth: 1120, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .onExitCommand { ui.selection = store.ancestors(of: node.id).last?.id }
        .onAppear { if node.isContainer && ui.tab != 4 && ui.tab != 5 { ui.tab = 3 } }
        .onChange(of: node.id) { _, _ in if node.isContainer { ui.tab = 3 } else if ui.tab > 2 { ui.tab = 0 } }
        .navigationTitle(node.name)
        .navigationSubtitle(path)
    }

    private var path: String {
        store.ancestors(of: node.id).map(\.name).joined(separator: " › ")
    }

    private var status: Status {
        (node.kind == .stromkreis || node.kind == .rcd) ? Eval.status(of: node) : Eval.subtreeStatus(node)
    }

    // Kopfbereich
    private var header: some View {
        VStack(alignment: .leading, spacing: 16) {
            headerContent
            if node.isContainer || node.kind == .kunde || node.kind == .gebaeude {
                let all = node.allNodes
                let items = all.filter { $0.kind == .stromkreis || $0.kind == .rcd }
                let st = items.map { Eval.status(of: $0) }
                HStack(spacing: 10) {
                    MetricTile(value: "\(all.filter { $0.kind == .rcd }.count)", label: "FI-Schalter", icon: "bolt.shield.fill", tint: .purple)
                    MetricTile(value: "\(all.filter { $0.kind == .stromkreis }.count)", label: "Stromkreise", icon: "bolt.fill", tint: .brand)
                    MetricTile(value: "\(all.flatMap { $0.records }.filter { $0.name == "MEASUREMENT" }.count)", label: "Messungen", icon: "waveform.path.ecg", tint: .teal)
                    MetricTile(value: "\(st.filter { $0 == .ok }.count)", label: "in Ordnung", icon: "checkmark.circle.fill", tint: .green)
                    MetricTile(value: "\(st.filter { $0 == .fail }.count)", label: "Mängel", icon: "exclamationmark.triangle.fill",
                               tint: st.contains(.fail) ? .red : .secondary)
                }
            }
        }
    }

    private var headerContent: some View {
        HStack(alignment: .center, spacing: 16) {
            KindIcon(kind: node.kind, size: 44)
            VStack(alignment: .leading, spacing: 4) {
                Breadcrumb(node: node)
                Text(node.kind == .objekt ? (ETCFormat.tagTitles[node.props["etc.tag"] ?? ""] ?? "Objekt") : node.kind.title)
                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary).textCase(.uppercase)
                TextField("Bezeichnung", text: Binding(get: { store.node(node.id)?.name ?? "" },
                                                       set: { v in store.update(node.id) { $0.name = v } }))
                    .textFieldStyle(.plain)
                    .font(.system(size: 22, weight: .bold))
                HStack(spacing: 8) {
                    StatusBadge(status: status)

                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 8) {
                if node.kind == .kunde {
                    HStack {
                        Button { ui.pendingUpload = node.id; ui.showDevice = true } label: {
                            Label("Ins Prüfgerät schreiben", systemImage: "square.and.arrow.up")
                        }
                        .controlSize(.large)
                        Button { exportPDF(node) } label: { Label("Protokoll erstellen", systemImage: "doc.richtext") }
                            .buttonStyle(.borderedProminent).controlSize(.large)
                    }
                }
                if !node.kind.childKinds.isEmpty && node.kind != .kunde {
                    HStack(spacing: 6) {
                        ForEach(node.kind.childKinds) { k in
                            Button { ui.selection = store.add(k, to: node.id) } label: { Label(k.title, systemImage: "plus") }
                                .buttonStyle(.bordered)
                        }
                    }
                }
            }
        }
    }

    /// Verteiler des Kunden groß und direkt anklickbar – mit Knopf zum Anlegen
    private var verteilerCards: some View {
        let vs = node.allNodes.filter { $0.isContainer && !(store.ancestors(of: $0.id).contains { $0.isContainer }) }
        return Card(title: "Verteiler", icon: "square.grid.3x3", tint: .orange) {
            if vs.isEmpty {
                Text("Noch kein Verteiler. Lege einen an und trage dort Zuleitung, FI- und LS-Schalter ein.")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 10)], spacing: 10) {
                ForEach(vs) { v in
                    Button { ui.selection = v.id; ui.tab = 3 } label: {
                        HStack(spacing: 10) {
                            KindIcon(kind: .verteiler, size: 34)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(v.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                                Text("\(v.allNodes.filter { $0.kind == .rcd }.count) FI · \(v.allNodes.filter { $0.kind == .stromkreis }.count) Stromkreise")
                                    .font(.system(size: 11)).foregroundStyle(.secondary)
                            }
                            Spacer()
                            StatusIcon(status: Eval.subtreeStatus(v))
                        }
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.04)))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .hoverLift()
                }
                Button { ui.selection = store.add(.verteiler, to: node.id); ui.tab = 3 } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "plus").font(.system(size: 16, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.accentColor))
                        Text("Verteiler anlegen").font(.system(size: 13, weight: .semibold))
                        Spacer()
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color(nsColor: .separatorColor), style: StrokeStyle(lineWidth: 1, dash: [4])))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    // Angaben
    @ViewBuilder private var details: some View {
        let fields = allFields.filter { !$0.measurement }
        if node.kind == .kunde {
            let groups: [(String, String, [String])] = [
                ("Kunde", "person", ["adresse", "plz", "ort", "telefon", "mail", "ansprechpartner", "auftrag"]),
                ("Anlage", "building.2", ["anlage", "zaehlernr", "zaehlerstand", "evu", "netz", "spannung", "frequenz"]),
                ("Prüfung", "checklist", ["pruefgrund", "norm", "pruefer", "datum", "beginn", "ende", "messgeraet", "kalibrierung"]),
                ("Protokoll", "doc.text", ["protokollnr", "protokollvorlage", "naechste", "zyklus", "instandsetzung", "protokollort", "bemerkung"]),
            ]
            let used = Set(groups.flatMap { $0.2 })
            VStack(spacing: 12) {
                ForEach(groups, id: \.0) { g in
                    Card(title: g.0, icon: g.1, tint: node.kind.tint) {
                        FieldGrid(id: node.id, fields: g.2.compactMap { k in fields.first { $0.key == k } })
                    }
                }
                let rest = fields.filter { !used.contains($0.key) }
                if !rest.isEmpty { Card(title: "Weitere Angaben", icon: "ellipsis") { FieldGrid(id: node.id, fields: rest) } }
            }
        } else {
            Card(title: "Angaben", icon: "square.and.pencil", tint: node.kind.tint) { FieldGrid(id: node.id, fields: fields) }
        }
    }

    // Messwerte mit Ampel
    /// Große Kacheln mit den wichtigsten Werten (grün/rot je Bewertung)
    private var valueTiles: some View {
        let p = node.props
        let checks = Eval.checks(for: node)
        func st(_ label: String) -> Status { checks.first { $0.label.hasPrefix(label) }?.status ?? .open }
        let items: [(String, String, String, Status)] = node.kind == .rcd ? [
            ("IΔ", p["ia"] ?? "", "mA", st("Auslösestrom")),
            ("tA", p["ta"] ?? "", "ms", st("Auslösezeit")),
            ("UΔN", p["ul"] ?? "", "V", st("Berührungsspannung")),
        ] : [
            ("RLO", p["rlo"] ?? "", "Ω", st("Schutzleiterwiderstand")),
            ("RISO", p["riso"] ?? "", "MΩ", st("Isolationswiderstand")),
            ("Zs", p["zs"] ?? "", "Ω", st("Abschaltbedingung")),
            ("Ik", (p["ik"] ?? "").isEmpty ? (p["ikln"] ?? "") : (p["ik"] ?? ""), "A", st("Abschaltbedingung")),
            ("ZL-N", p["zln"] ?? "", "Ω", .open),
        ]
        return HStack(spacing: 10) {
            ForEach(items, id: \.0) { it in
                VStack(alignment: .leading, spacing: 4) {
                    Text(it.0).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(it.1.isEmpty ? "–" : it.1).font(.system(size: 22, weight: .semibold, design: .rounded)).monospacedDigit()
                        Text(it.2).font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                    .foregroundStyle(it.1.isEmpty ? Color.secondary : (it.3 == .fail ? Color.red : (it.3 == .ok ? Color.green : Color.primary)))
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor)).shadow(color: .black.opacity(0.06), radius: 3, y: 1))
                .overlay(alignment: .bottom) {
                    Capsule().fill(it.1.isEmpty ? Color.clear : (it.3 == .fail ? Color.red : (it.3 == .ok ? Color.green : Color.brand)))
                        .frame(height: 3).padding(.horizontal, 12).padding(.bottom, 4)
                }
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color(nsColor: .separatorColor), lineWidth: 0.5))
            }
        }
    }

    private var measurements: some View {
        VStack(spacing: 12) {
            if node.kind == .stromkreis || node.kind == .rcd { valueTiles }
            Card(title: "Messwerte", icon: "gauge.with.dots.needle.33percent", tint: .teal) {
                FieldGrid(id: node.id, fields: allFields.filter { $0.measurement })
            }
            Card(title: "Bewertung", icon: "checkmark.seal", tint: .green) {
                let checks = Eval.checks(for: node)
                VStack(spacing: 0) {
                    ForEach(Array(checks.enumerated()), id: \.element.id) { i, c in
                        HStack(spacing: 10) {
                            StatusIcon(status: c.status)
                            Text(c.label).frame(width: 220, alignment: .leading)
                            Text(c.value).monospacedDigit()
                            Spacer()
                            Text(c.limit).foregroundStyle(.secondary)
                        }
                        .font(.system(size: 12))
                        .padding(.vertical, 6).padding(.horizontal, 8)
                        .background(RoundedRectangle(cornerRadius: 6).fill(c.status == .fail ? Color.red.opacity(0.08) : (i % 2 == 0 ? Color.clear : Color.primary.opacity(0.03))))
                    }
                }
            }
            if !DeviceData.measurements(node).isEmpty || !DeviceData.reports(node).isEmpty {
                Card(title: "Messungen vom Prüfgerät", icon: "cable.connector") {
                    DeviceMeasurementsView(node: node).padding(.horizontal, -16).padding(.bottom, -12)
                }
            }
        }
    }

    // Übersicht für Kunde, Gebäude, Verteiler
    private var overview: some View {
        let items = node.allNodes.filter { $0.kind == .stromkreis || $0.kind == .rcd }
        let st = items.map { Eval.status(of: $0) }
        return VStack(spacing: 12) {
            HStack(spacing: 12) {
                StatTile(value: node.allNodes.filter { $0.kind == .verteiler }.count, label: "Verteiler", color: .orange)
                StatTile(value: node.allNodes.filter { $0.kind == .stromkreis }.count, label: "Stromkreise", color: .teal)
                StatTile(value: node.allNodes.filter { $0.kind == .rcd }.count, label: "RCDs", color: .purple)
                StatTile(value: st.filter { $0 == .ok }.count, label: "in Ordnung", color: .green)
                StatTile(value: st.filter { $0 == .fail }.count, label: "Mängel", color: .red)
                StatTile(value: st.filter { $0 == .open }.count, label: "offen", color: .gray)
            }
            if !node.children.isEmpty {
                Card(title: "Enthält", icon: "list.bullet") {
                    VStack(spacing: 2) {
                        ForEach(node.children) { c in
                            Button { ui.selection = c.id } label: {
                                HStack(spacing: 10) {
                                    KindIcon(kind: c.kind, size: 22)
                                    Text(c.name)
                                    Spacer()
                                    if c.kind == .stromkreis || c.kind == .rcd { StatusIcon(status: Eval.status(of: c)) }
                                    else if !c.children.isEmpty { StatusIcon(status: Eval.subtreeStatus(c)) }
                                    Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                                }
                                .font(.system(size: 12))
                                .padding(.vertical, 5).padding(.horizontal, 6)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            if !DeviceData.measurements(node).isEmpty || !DeviceData.reports(node).isEmpty {
                Card(title: "Messungen vom Prüfgerät", icon: "cable.connector") {
                    DeviceMeasurementsView(node: node).padding(.horizontal, -16).padding(.bottom, -12)
                }
            }
        }
    }
}

/// Klickbarer Pfad: Start › Kunde › Verteiler › …
struct Breadcrumb: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UIState
    let node: Node
    var body: some View {
        HStack(spacing: 4) {
            Button { ui.selection = nil } label: { Image(systemName: "house.fill") }
                .buttonStyle(.plain).foregroundStyle(.secondary).help("Startseite")
            ForEach(store.ancestors(of: node.id)) { a in
                Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold)).foregroundStyle(.tertiary)
                Button { ui.selection = a.id } label: {
                    HStack(spacing: 4) {
                        Image(systemName: a.kind.icon).foregroundStyle(a.kind.tint)
                        Text(a.name).lineLimit(1)
                    }
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Zu \(a.name)")
            }
        }
        .font(.system(size: 12, weight: .medium))
    }
}

/// Reiterleiste als Pillen mit Symbol
struct PillTabs: View {
    let tabs: [(Int, String, String)]
    let selection: Int
    let tint: Color
    let select: (Int) -> Void

    var body: some View {
        HStack(spacing: 4) {
            ForEach(tabs, id: \.0) { t in
                let on = t.0 == selection
                Button { select(t.0) } label: {
                    Label(t.1, systemImage: t.2)
                        .font(.system(size: 12, weight: on ? .semibold : .regular))
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(Capsule().fill(on ? tint.opacity(0.18) : Color.clear))
                        .foregroundStyle(on ? tint : Color.secondary)
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Capsule().fill(Color.primary.opacity(0.05)))
    }
}

/// Leichtes Anheben beim Darüberfahren
struct HoverLift: ViewModifier {
    final class Box: ObservableObject { @Published var on = false }
    @StateObject private var box = Box()
    func body(content: Content) -> some View {
        content
            .brightness(box.on ? -0.02 : 0)
            .animation(.easeOut(duration: 0.15), value: box.on)
            .onHover { box.on = $0 }
    }
}

extension View { func hoverLift() -> some View { modifier(HoverLift()) } }

/// Kennzahl mit Symbol (Kopfbereich)
struct MetricTile: View {
    let value: String
    let label: String
    let icon: String
    let tint: Color
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(tint)
                .frame(width: 32, height: 32)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(tint.opacity(0.12)))
            VStack(alignment: .leading, spacing: 0) {
                Text(value).font(.system(size: 20, weight: .bold, design: .rounded)).monospacedDigit()
                Text(label).font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(nsColor: .controlBackgroundColor))
            .shadow(color: .black.opacity(0.06), radius: 3, y: 1))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color(nsColor: .separatorColor).opacity(0.6), lineWidth: 0.5))
    }
}

struct StatTile: View {
    let value: Int
    let label: String
    let color: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(value)").font(.system(size: 24, weight: .bold, design: .rounded)).foregroundStyle(color)
            Text(label).font(.system(size: 11)).foregroundStyle(.secondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.primary.opacity(0.07)))
    }
}
