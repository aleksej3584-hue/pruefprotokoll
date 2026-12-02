import SwiftUI

/// Messwerte aller Stromkreise und RCDs eines Verteilers als Tabelle (schnelle Handeingabe)
struct MeasureTable: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UIState
    let verteilerID: UUID

    var body: some View {
        if let v = store.node(verteilerID) {
            let rcds = v.allNodes.filter { $0.kind == .rcd }
            let zul = v.kind == .stromkreis ? v : v.children.first { $0.kind == .stromkreis && $0.name.lowercased().hasPrefix("zuleitung") }
            let circuits = v.allNodes.filter { $0.kind == .stromkreis && $0.id != zul?.id }
            VStack(spacing: 12) {
                // Zuleitung wird gemessen wie ein Stromkreis (in der Gerätedatei ein normaler CIRCUIT direkt im Verteiler)
                if let z = zul {
                    Card(title: "Zuleitung", icon: "arrow.down.to.line", tint: .blue) {
                        Grid(alignment: .leading, horizontalSpacing: 6, verticalSpacing: 6) {
                            GridRow {
                                head(""); head("Besicht."); head("RLO Ω"); head("RISO MΩ"); head("Zs Ω"); head("Ik L-PE")
                                head("ZL-N Ω"); head("Ik L-N"); head("RE Ω"); head("U V"); head("Drehfeld"); head("Erprob.")
                            }
                            GridRow {
                                StatusIcon(status: Eval.status(of: z))
                                ioPicker(z.id, "sicht")
                                field(z.id, "rlo").frame(width: 60)
                                field(z.id, "riso").frame(width: 64)
                                field(z.id, "zs").frame(width: 60)
                                field(z.id, "ik").frame(width: 60)
                                field(z.id, "zln").frame(width: 60)
                                field(z.id, "ikln").frame(width: 60)
                                field(z.id, "re").frame(width: 60)
                                field(z.id, "uln").frame(width: 56)
                                Picker("", selection: Binding(get: { store.node(z.id)?.props["drehfeld"] ?? "" },
                                                              set: { v in store.update(z.id) { $0.props["drehfeld"] = v.isEmpty ? nil : v } })) {
                                    Text("–").tag(""); Text("rechts").tag("rechts"); Text("links").tag("links")
                                }
                                .labelsHidden().frame(width: 84)
                                ioPicker(z.id, "erprobung")
                            }
                        }
                        if !DeviceData.measurements(z).isEmpty {
                            Text("\(DeviceData.measurements(z).count) Messung(en) vom Prüfgerät – Details über „›“ in der Zuleitung.")
                                .font(.system(size: 11)).foregroundStyle(.secondary)
                        }
                    }
                }
                if !rcds.isEmpty {
                    Card(title: "FI-Prüfung", icon: "bolt.shield", tint: .purple) {
                        Grid(alignment: .leading, horizontalSpacing: 6, verticalSpacing: 6) {
                            GridRow {
                                head(""); head("RCD"); head("IΔ mA"); head("tA ms"); head("UΔN V"); head("Prüftaste"); head("")
                            }
                            ForEach(rcds) { r in
                                Divider().opacity(0.5)
                                GridRow {
                                    StatusIcon(status: Eval.status(of: r))
                                    Text(r.name).font(.system(size: 12)).frame(minWidth: 120, alignment: .leading)
                                    field(r.id, "ia").frame(width: 70)
                                    field(r.id, "ta").frame(width: 70)
                                    field(r.id, "ul").frame(width: 70)
                                    ioPicker(r.id, "taste")
                                    open(r.id)
                                }
                            }
                        }
                    }
                }
                Card(title: "Stromkreise", icon: "bolt", tint: .teal) {
                    if circuits.isEmpty {
                        Text("Noch keine Stromkreise – im Reiter „Stromkreise eingeben“ anlegen.")
                            .font(.system(size: 12)).foregroundStyle(.secondary)
                    } else {
                        Grid(alignment: .leading, horizontalSpacing: 6, verticalSpacing: 6) {
                            GridRow {
                                head(""); head("Nr."); head("Stromkreis"); head("Besicht."); head("RLO Ω"); head("RISO MΩ")
                                head("Zs Ω"); head("Ik L-PE"); head("ZL-N Ω"); head("Ik L-N"); head("Erprob."); head("")
                            }
                            ForEach(circuits) { c in
                                Divider().opacity(0.5)
                                GridRow {
                                    StatusIcon(status: Eval.status(of: c))
                                    Text(c.props["nr"] ?? "").font(.system(size: 12)).foregroundStyle(.secondary)
                                    Text(c.name).font(.system(size: 12)).frame(minWidth: 110, alignment: .leading)
                                    ioPicker(c.id, "sicht")
                                    field(c.id, "rlo").frame(width: 64)
                                    field(c.id, "riso").frame(width: 70)
                                    field(c.id, "zs").frame(width: 64)
                                    field(c.id, "ik").frame(width: 64)
                                    field(c.id, "zln").frame(width: 64)
                                    field(c.id, "ikln").frame(width: 64)
                                    ioPicker(c.id, "erprobung")
                                    open(c.id)
                                }
                            }
                        }
                    }
                    HStack {
                        Button("Besichtigung und Erprobung überall i.O.") { store.markAllInspected(verteilerID) }
                        Button("Werte aus Gerätedaten neu übernehmen") { store.refillFromDevice(verteilerID) }
                    }
                    .controlSize(.small)
                }
                Text("Grün = Grenzwert eingehalten, Rot = Mangel, Grau = noch offen. Zahlen mit Komma oder Punkt, z. B. 0,35.")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
        }
    }

    private func head(_ s: String) -> some View {
        Text(s).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
    }

    private func field(_ id: UUID, _ key: String) -> some View {
        ComboField(text: Binding(get: { store.node(id)?.props[key] ?? "" }, set: { v in store.update(id) { $0.props[key] = v } }),
                   options: [], unit: "")
    }

    private func ioPicker(_ id: UUID, _ key: String) -> some View {
        Picker("", selection: Binding(get: { store.node(id)?.props[key] ?? "" },
                                      set: { v in store.update(id) { $0.props[key] = v.isEmpty ? nil : v } })) {
            Text("–").tag("")
            Text("i.O.").tag("i.O.")
            Text("n.i.O.").tag("n.i.O.")
        }
        .labelsHidden()
        .pickerStyle(.segmented)
        .fixedSize()
    }

    private func open(_ id: UUID) -> some View {
        Button { ui.selection = id } label: { Image(systemName: "chevron.right.circle") }
            .buttonStyle(.borderless).foregroundStyle(.secondary).help("Details öffnen")
    }
}
