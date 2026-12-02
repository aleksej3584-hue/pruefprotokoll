import SwiftUI

extension Store {
    /// Knoten unter einen anderen Elternknoten verschieben (z. B. Stromkreis hinter einen anderen RCD)
    func move(_ id: UUID, to parent: UUID) {
        guard id != parent, var n = node(id), !(n.allNodes.contains { $0.id == parent }) else { return }
        var r = roots
        guard Store.remove(id, in: &r) else { return }
        n.id = id
        guard Store.modify(parent, in: &r, { $0.children.append(n) }) else { return }
        roots = r
    }

    /// Mehrere Stromkreise auf einmal anlegen (fortlaufend nummeriert)
    func addCircuits(_ count: Int, to parent: UUID) {
        for _ in 0..<count { _ = add(.stromkreis, to: parent) }
    }
}

/// Schnelleingabe eines Verteilers: RCDs und Stromkreise als Tabelle, danach direkt zum Prüfgerät senden
struct StructureEditor: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UIState
    let verteilerID: UUID
    @StateObject private var planImport = PlanImportToggle()

    var body: some View {
        if let v = store.node(verteilerID) {
            let rcds = v.children.filter { $0.kind == .rcd }
            // Im PROFITEST kann die Zuleitung selbst der „Verteiler“ sein (FI und LS hängen darunter)
            let zul = v.kind == .stromkreis ? v : v.children.first { $0.kind == .stromkreis && isZuleitung($0) }
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "doc.viewfinder").foregroundStyle(.teal)
                    Text("Foto vom Verteiler oder Schaltplan einlesen – Ergebnis wird vor der Übernahme angezeigt.")
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                    Spacer()
                    Button { planImport.show = true } label: { Label("Aus Foto / Schaltplan …", systemImage: "camera.viewfinder") }
                        .controlSize(.small)
                }
                .sheet(isPresented: $planImport.show) { PlanImportSheet(verteilerID: verteilerID).environmentObject(store) }
                // 1. Zuleitung – kommt vor den FI-Schaltern
                Card(title: "1  Zuleitung (Einspeisung des Verteilers)", icon: "arrow.down.to.line", tint: .blue) {
                    if let z = zul {
                        Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 6) {
                            GridRow { head("Leitung"); head("Adern"); head("mm²"); head("PE mm²"); head("Vorsicherung"); head("In A"); head("") }
                            GridRow {
                                combo(z.id, "leitung", Catalog.leitungsarten).frame(width: 150)
                                combo(z.id, "adern", Catalog.adern).frame(width: 70)
                                combo(z.id, "querschnitt", Catalog.querschnitte).frame(width: 80)
                                pePicker(z.id).frame(width: 150)
                                combo(z.id, "char", Catalog.charakteristik).frame(width: 170)
                                combo(z.id, "inenn", Catalog.nennstrom).frame(width: 80)
                                deleteButton(z.id)
                            }
                        }
                    } else {
                        Button { addZuleitung() } label: { Label("Zuleitung anlegen", systemImage: "plus") }.controlSize(.small)
                    }
                }

                Card(title: "2  FI-Schalter (RCD)", icon: "bolt.shield", tint: .purple) {
                    if rcds.isEmpty { Text("Noch kein FI-Schalter. Mit „FI hinzufügen“ anlegen.").foregroundStyle(.secondary).font(.system(size: 12)) }
                    else {
                        Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 6) {
                            GridRow {
                                head("Bezeichnung"); head("Typ"); head("IΔN mA"); head("In A"); head("Art"); head("Stromkreise"); Text("")
                            }
                            ForEach(rcds) { r in
                                Divider().opacity(0.5)
                                GridRow {
                                    nameField(r.id).frame(minWidth: 160)
                                    combo(r.id, "typ", Catalog.rcdTyp).frame(width: 70)
                                    combo(r.id, "idn", Catalog.rcdIdn).frame(width: 80)
                                    combo(r.id, "inenn", Catalog.rcdIn).frame(width: 70)
                                    combo(r.id, "art", Catalog.rcdArt).frame(width: 120)
                                    Text("\(r.children.filter { $0.kind == .stromkreis }.count)").foregroundStyle(.secondary)
                                    deleteButton(r.id)
                                }
                            }
                        }
                    }
                    Button { _ = store.add(.rcd, to: verteilerID) } label: { Label("FI hinzufügen", systemImage: "plus") }
                        .controlSize(.small)
                }

                Card(title: "3  Stromkreise (LS-Schalter)", icon: "bolt", tint: .teal) {
                    let circuits = circuitsWithRCD(v)
                    if circuits.isEmpty { Text("Noch keine Stromkreise angelegt.").foregroundStyle(.secondary).font(.system(size: 12)) }
                    else {
                        Grid(alignment: .leading, horizontalSpacing: 6, verticalSpacing: 6) {
                            GridRow {
                                head("Nr."); head("Bezeichnung"); head("LS / Sicherung"); head("In A"); head("Leitung"); head("Adern"); head("mm²"); head("hinter FI"); Text("")
                            }
                            ForEach(circuits, id: \.0.id) { c, rcd in
                                Divider().opacity(0.5)
                                GridRow {
                                    combo(c.id, "nr", []).frame(width: 46)
                                    nameField(c.id).frame(minWidth: 150)
                                    combo(c.id, "char", Catalog.charakteristik).frame(width: 80)
                                    combo(c.id, "inenn", Catalog.nennstrom).frame(width: 66)
                                    combo(c.id, "leitung", Catalog.leitungsarten).frame(width: 96)
                                    combo(c.id, "adern", Catalog.adern).frame(width: 56)
                                    combo(c.id, "querschnitt", Catalog.querschnitte).frame(width: 64)
                                    Picker("", selection: Binding(get: { rcd?.id ?? verteilerID },
                                                                  set: { store.move(c.id, to: $0) })) {
                                        Text("—").tag(verteilerID)
                                        ForEach(rcds) { r in Text(r.name).tag(r.id) }
                                    }
                                    .labelsHidden().frame(width: 130)
                                    deleteButton(c.id)
                                }
                            }
                        }
                    }
                    HStack {
                        Button { _ = store.add(.stromkreis, to: verteilerID) } label: { Label("Stromkreis (LS)", systemImage: "plus") }
                        Menu("Mehrere auf einmal") {
                            ForEach([3, 6, 12, 24], id: \.self) { n in Button("\(n) Stromkreise") { store.addCircuits(n, to: verteilerID) } }
                        }
                        .fixedSize()
                    }
                    .controlSize(.small)
                }

                Card(title: "Zum Prüfgerät", icon: "cable.connector", tint: .green) {
                    HStack(alignment: .center, spacing: 12) {
                        Text("Wenn alles eingetragen ist, wird der Verteiler mit allen RCDs und Stromkreisen ins Prüfgerät geschrieben. Vorher wird automatisch gesichert, was im Gerät ist.")
                            .font(.system(size: 12)).foregroundStyle(.secondary)
                        Spacer()
                        Button { sendToDevice() } label: { Label("Ins Prüfgerät schreiben", systemImage: "square.and.arrow.up") }
                            .buttonStyle(.borderedProminent).controlSize(.large)
                    }
                }
            }
        }
    }

    /// PE-Querschnitt: Standard „wie Außenleiter“, nur bei reduziertem Schutzleiter eine eigene Größe (z. B. 4×95/50)
    private func pePicker(_ id: UUID) -> some View {
        Picker("", selection: Binding(get: { store.node(id)?.props["pe"] ?? "" },
                                      set: { v in store.update(id) { $0.props["pe"] = v.isEmpty ? nil : v } })) {
            Text("wie Außenleiter").tag("")
            Divider()
            ForEach(Catalog.querschnitte, id: \.self) { Text("\($0) mm²").tag($0) }
        }
        .labelsHidden()
    }

    private func isZuleitung(_ n: Node) -> Bool { n.name.lowercased().hasPrefix("zuleitung") }

    /// Zuleitung als ersten Eintrag im Verteiler anlegen (vor allen FI)
    private func addZuleitung() {
        let z = store.add(.stromkreis, to: verteilerID)
        store.update(z) { $0.name = "Zuleitung"; $0.props["nr"] = "0"; $0.props["adern"] = "5"; $0.props["querschnitt"] = "10"
            $0.props["char"] = "gL/gG <5s"; $0.props["inenn"] = "35" }
        store.update(verteilerID) { v in
            if let i = v.children.firstIndex(where: { $0.id == z }) { let n = v.children.remove(at: i); v.children.insert(n, at: 0) }
        }
    }

    private func circuitsWithRCD(_ v: Node) -> [(Node, Node?)] {
        var out: [(Node, Node?)] = []
        for c in v.children {
            if c.kind == .stromkreis && !isZuleitung(c) { out.append((c, nil)) }
            if c.kind == .rcd { for s in c.children where s.kind == .stromkreis { out.append((s, c)) } }
        }
        return out.sorted { (Int($0.0.props["nr"] ?? "") ?? 9999) < (Int($1.0.props["nr"] ?? "") ?? 9999) }
    }

    private func sendToDevice() {
        let customer = (store.ancestors(of: verteilerID) + [store.node(verteilerID)].compactMap { $0 }).first { $0.kind == .kunde }
        ui.pendingUpload = customer?.id
        ui.showDevice = true
    }

    private func head(_ s: String) -> some View {
        Text(s).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
    }

    private func nameField(_ id: UUID) -> some View {
        ComboField(text: Binding(get: { store.node(id)?.name ?? "" }, set: { v in store.update(id) { $0.name = v } }),
                   options: [], unit: "")
    }

    private func combo(_ id: UUID, _ key: String, _ options: [String]) -> some View {
        ComboField(text: Binding(get: { store.node(id)?.props[key] ?? "" }, set: { v in store.update(id) { $0.props[key] = v } }),
                   options: options, unit: "")
    }

    private func deleteButton(_ id: UUID) -> some View {
        Button(role: .destructive) { store.delete(id) } label: { Image(systemName: "trash") }
            .buttonStyle(.borderless).foregroundStyle(.secondary)
    }
}
