import AppKit
import SwiftUI

struct ChecklistPane: View {
    @EnvironmentObject var store: Store
    let id: UUID

    var body: some View {
        VStack(spacing: 12) {
            ForEach(Checklist.allCases) { list in
                VStack(spacing: 0) {
                    HStack {
                        Text(list.title).font(.system(size: 12, weight: .semibold))
                        Spacer()
                        Button(list == .protokollierung ? "Alle ja" : "Alle i.O.") { setAll(list, list.choices[0]) }
                        Button("Zurücksetzen") { setAll(list, "") }
                    }
                    .controlSize(.small)
                    .padding(.horizontal, 8).frame(height: 28)
                    .background(Color(nsColor: .controlBackgroundColor))
                    .overlay(alignment: .bottom) { Divider() }
                    ForEach(Array(list.items.enumerated()), id: \.offset) { i, item in
                        PropertyRow(label: item, index: i) {
                            Picker("", selection: binding(Checklist.key(list, item))) {
                                Text("—").tag("")
                                ForEach(list.choices, id: \.self) { Text($0).tag($0) }
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                            .fixedSize()
                        }
                    }
                }
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color(nsColor: .separatorColor)))
            }
            Button("Besichtigung und Erprobung aller Stromkreise und RCDs dieses Kunden auf i.O. setzen") {
                store.markAllInspected(id)
            }
            .controlSize(.small)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
    }

    private func binding(_ key: String) -> Binding<String> {
        Binding(get: { store.node(id)?.props[key] ?? "" },
                set: { v in store.update(id) { $0.props[key] = v.isEmpty ? nil : v } })
    }

    private func setAll(_ list: Checklist, _ v: String) {
        store.update(id) { n in
            for item in list.items { n.props[Checklist.key(list, item)] = v.isEmpty ? nil : v }
        }
    }
}

extension Store {
    /// Besichtigung/Erprobung (Stromkreise) und Prüftaste (RCDs) im Teilbaum auf i.O. setzen, wo noch leer
    func markAllInspected(_ id: UUID) {
        func walk(_ n: inout Node) {
            if n.kind == .stromkreis {
                for k in ["sicht", "erprobung"] where (n.props[k] ?? "").isEmpty { n.props[k] = "i.O." }
            }
            if n.kind == .rcd, (n.props["taste"] ?? "").isEmpty { n.props["taste"] = "i.O." }
            for i in n.children.indices { walk(&n.children[i]) }
        }
        update(id) { walk(&$0) }
    }

    /// Messwertfelder aus den gespeicherten Gerätemessungen neu befüllen (überschreibt)
    func refillFromDevice(_ id: UUID) {
        func walk(_ n: inout Node) {
            DeviceData.fillFields(&n, overwrite: true)
            for i in n.children.indices { walk(&n.children[i]) }
        }
        update(id) { walk(&$0) }
    }
}

// MARK: - Gerätemessungen anzeigen

struct DeviceMeasurementsView: View {
    let node: Node

    var body: some View {
        let ms = DeviceData.measurements(node)
        let reps = DeviceData.reports(node)
        if !ms.isEmpty || !reps.isEmpty {
            VStack(spacing: 0) {
                GridHeader(left: "Messung am Prüfgerät", right: "Ergebnisse")
                ForEach(Array(ms.enumerated()), id: \.element.id) { i, m in
                    HStack(alignment: .top, spacing: 0) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 4) {
                                StatusIcon(status: m.passed == false ? .fail : (m.passed == true ? .ok : .open))
                                Text(m.title).bold()
                            }
                            Text(m.date).foregroundStyle(.secondary)
                            let info = m.params.filter { ["ZLPE Leiter", "ZLN-IK Leiter", "RISO - Leiter", "RISO - Nennspannung",
                                                          "RCD - Welle", "RCD - Faktor IDN", "STKR - Welle"].contains($0.0) }
                                .map { $0.1 }.joined(separator: " · ")
                            if !info.isEmpty { Text(info).foregroundStyle(.secondary) }
                        }
                        .frame(width: 240, alignment: .leading).padding(.horizontal, 8)
                        Divider()
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(m.results.filter { !["f", "ULN"].contains($0.variable) || m.results.count <= 2 }) { r in
                                HStack {
                                    Text(r.variable).frame(width: 90, alignment: .leading)
                                    Text(DeviceData.display(r)).monospacedDigit()
                                    Spacer()
                                    Text(DeviceData.limitText(r)).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8)
                    }
                    .font(.system(size: 12))
                    .padding(.vertical, 4)
                    .background(i % 2 == 0 ? Color.clear : Color(nsColor: .alternatingContentBackgroundColors[1]))
                    .overlay(alignment: .bottom) { Divider().opacity(0.5) }
                }
                ForEach(Array(reps.enumerated()), id: \.element.id) { i, r in
                    PropertyRow(label: "\(r.type) (\(r.date))", index: ms.count + i) {
                        Text(r.text)
                    }
                }
            }
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color(nsColor: .separatorColor)))
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
    }
}

// MARK: - Einstellungen (Auftragnehmer)

struct SettingsView: View {
    @AppStorage("an.firma") var firma = ""
    @AppStorage("an.anschrift") var anschrift = ""
    @AppStorage("an.plzort") var plzort = ""
    @AppStorage("an.telefon") var telefon = ""
    @AppStorage("an.pruefer") var pruefer = ""
    @AppStorage("an.messgeraet") var messgeraet = ""
    @AppStorage("an.ort") var ort = ""
    @AppStorage("an.logo") var logo = ""
    @AppStorage("etc.programm") var etcProgramm = ""
    @StateObject private var etc = ETCStatus()

    var body: some View {
        Form {
            Section("Auftragnehmer (erscheint im Protokoll)") {
                TextField("Firma", text: $firma)
                TextField("Straße", text: $anschrift)
                TextField("PLZ Ort", text: $plzort)
                TextField("Telefon", text: $telefon)
                HStack {
                    TextField("Logo (Bilddatei, oben links im Protokoll)", text: $logo)
                    Button("Wählen …") {
                        let p = NSOpenPanel()
                        p.allowedContentTypes = [.image]
                        if p.runModal() == .OK, let u = p.url { logo = u.path }
                    }
                }
            }
            Section("Vorbelegung für neue Kunden") {
                TextField("Prüfer", text: $pruefer)
                TextField("Messgerät", text: $messgeraet)
                TextField("Ort (Unterschrift)", text: $ort)
            }
            Section("ETC-Software (für ETC-Protokoll und ETC-Messwerttabelle)") {
                HStack {
                    TextField("Ordner „Electric Testing Center“", text: $etcProgramm, prompt: Text("automatisch suchen"))
                    Button("Wählen …") {
                        let p = NSOpenPanel()
                        p.canChooseDirectories = true; p.canChooseFiles = false
                        if p.runModal() == .OK, let u = p.url { etcProgramm = u.path; etc.refresh() }
                    }
                }
                .onSubmit { etc.refresh() }
                Text(etc.text).font(.system(size: 11)).foregroundStyle(.secondary)
                Button("Vorlage neu einlesen") { etc.refresh() }.controlSize(.small)
            }
            PlanSettingsSection()
        }
        .formStyle(.grouped)
        .frame(width: 460)
    }
}

/// Fundstatus der ETC-Berichtsvorlage für die Einstellungen
final class ETCStatus: ObservableObject {
    @Published var text = ""
    init() { update(ETCLayout.load()) }
    func refresh() { update(ETCLayout.load(reload: true)) }
    private func update(_ t: ETCTemplate?) {
        text = t.map { "Gefunden: \($0.quelle)" }
            ?? "Keine ETC-Berichtsvorlage gefunden. Ohne sie gibt es kein ETC-Protokoll, und der Verteiler-Prüfung fehlt die ETC-Messwerttabelle."
    }
}
