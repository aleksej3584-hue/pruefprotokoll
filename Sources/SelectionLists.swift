import SwiftUI

/// Auswahllisten des PROFITEST (Prüfer, Standorte, Mängeltexte …).
/// Bearbeitet werden nur reine Textlisten; Änderungen gehen beim nächsten „Struktur zum Gerät senden“ mit.
enum SelectionLists {
    /// Listen, deren Einträge reiner Text sind (Kennungen nur fortlaufend)
    static let editableIDs = [24, 64, 9, 46, 58, 59, 60, 61, 62, 63]

    struct List: Identifiable {
        let id: Int
        let title: String
        var items: [String]
        let idWidth: Int
        let maxCount: Int
        let maxChars: Int
        let fixedSlots: Bool       // Barcode-Listen: feste Anzahl Plätze
    }

    /// Neueste Gerätedatei (eigene Downloads oder ETC-Transfer)
    static func latestDeviceFile() -> URL? {
        let dirs = [DeviceSync.receiveDir, DeviceSync.etcTransfer.appendingPathComponent("Receive/Database"),
                    DeviceSync.sendDir, DeviceSync.etcTransfer.appendingPathComponent("Send/Database")]
        let files = dirs.flatMap { d in
            ((try? FileManager.default.contentsOfDirectory(at: d, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [])
                .filter { $0.pathExtension.lowercased() == "xml" }
        }
        return files.max {
            ((try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast)
                < ((try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast)
        }
    }

    static func load() -> [List] {
        guard let url = latestDeviceFile(), let doc = try? XMLDocument(contentsOf: url, options: []),
              let sl = doc.rootElement()?.elements(forName: "SELECTIONLISTS").first else { return [] }
        var out: [List] = []
        for l in sl.elements(forName: "SELECTIONLIST") {
            guard let id = Int(l.attribute(forName: "id")?.stringValue ?? ""), editableIDs.contains(id) else { continue }
            let items = l.elements(forName: "LISTITEM")
            let count = Int(l.attribute(forName: "count")?.stringValue ?? "") ?? items.count
            let max = Int(l.attribute(forName: "max")?.stringValue ?? "") ?? 70
            var texts = items.map { $0.attribute(forName: "txt")?.stringValue ?? "" }
            if let saved = UserDefaults.standard.stringArray(forKey: "sll.\(id)") { texts = saved }
            out.append(List(id: id, title: l.attribute(forName: "txt")?.stringValue ?? "Liste \(id)", items: texts,
                            idWidth: items.first?.attribute(forName: "id")?.stringValue?.count ?? 1,
                            maxCount: max, maxChars: Int(l.attribute(forName: "txtsize")?.stringValue ?? "") ?? 63,
                            fixedSlots: count == max))
        }
        return out.sorted { editableIDs.firstIndex(of: $0.id)! < editableIDs.firstIndex(of: $1.id)! }
    }

    static func save(_ l: List) { UserDefaults.standard.set(l.items, forKey: "sll.\(l.id)") }
    static func reset(_ id: Int) { UserDefaults.standard.removeObject(forKey: "sll.\(id)") }

    /// Eigene Änderungen in eine Auswahlliste (aus der Gerätedatei) übernehmen
    static func apply(to l: XMLElement) {
        guard let id = Int(l.attribute(forName: "id")?.stringValue ?? ""), editableIDs.contains(id),
              let texts = UserDefaults.standard.stringArray(forKey: "sll.\(id)") else { return }
        let old = l.elements(forName: "LISTITEM")
        let width = old.first?.attribute(forName: "id")?.stringValue?.count ?? 1
        let start = Int(old.first?.attribute(forName: "id")?.stringValue ?? "1") ?? 1
        let maxChars = Int(l.attribute(forName: "txtsize")?.stringValue ?? "") ?? 63
        for o in old { o.detach() }
        for (i, t) in texts.enumerated() {
            let e = XMLElement(name: "LISTITEM")
            let num = String(start + i)
            let idText = width > num.count ? String(repeating: "0", count: width - num.count) + num : num
            e.addAttribute(XMLNode.attribute(withName: "id", stringValue: idText) as! XMLNode)
            e.addAttribute(XMLNode.attribute(withName: "txt", stringValue: String(t.prefix(maxChars))) as! XMLNode)
            l.addChild(e)
        }
        l.attribute(forName: "count")?.stringValue = "\(texts.count)"
        if let sel = Int(l.attribute(forName: "selected")?.stringValue ?? ""), sel >= texts.count {
            l.attribute(forName: "selected")?.stringValue = "0"
        }
    }

    /// Einträge einer Liste für die Auswahlfelder der App (z. B. Prüfer)
    static func values(_ id: Int) -> [String] {
        (UserDefaults.standard.stringArray(forKey: "sll.\(id)") ?? []).filter { !$0.isEmpty }
    }
}

final class SelectionListState: ObservableObject {
    @Published var lists: [SelectionLists.List] = SelectionLists.load()
    @Published var current = 0
}

struct SelectionListEditor: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var st = SelectionListState()
    private var lists: [SelectionLists.List] { get { st.lists } nonmutating set { st.lists = newValue } }
    private var current: Int { get { st.current } nonmutating set { st.current = newValue } }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Auswahllisten des Prüfgeräts").font(.title2.bold())
                Spacer()
                Button("Fertig") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            if lists.isEmpty {
                Text("Noch keine Gerätedaten vorhanden. Bitte zuerst „Daten vom Gerät holen“.").foregroundStyle(.secondary)
            } else {
                HSplitView {
                    List(selection: Binding(get: { current }, set: { current = $0 ?? 0 })) {
                        ForEach(Array(lists.enumerated()), id: \.offset) { i, l in Text(l.title).tag(i) }
                    }
                    .frame(minWidth: 200, maxWidth: 240)
                    editor(index: min(current, lists.count - 1))
                        .frame(minWidth: 380)
                }
                Text("Änderungen werden beim nächsten „Struktur zum Gerät senden“ mit übertragen.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(width: 700, height: 520)
    }

    @ViewBuilder func editor(index i: Int) -> some View {
        let l = lists[i]
        VStack(alignment: .leading, spacing: 6) {
            Text(l.fixedSlots ? "\(l.maxCount) feste Plätze, max. \(l.maxChars) Zeichen"
                              : "bis \(l.maxCount) Einträge, max. \(l.maxChars) Zeichen")
                .font(.caption).foregroundStyle(.secondary)
            List {
                ForEach(st.lists[i].items.indices, id: \.self) { j in
                    HStack {
                        Text("\(j + 1)").frame(width: 30, alignment: .trailing).foregroundStyle(.secondary).monospacedDigit()
                        TextField("", text: Binding(get: { st.lists[i].items[j] },
                                                    set: { st.lists[i].items[j] = String($0.prefix(l.maxChars)); SelectionLists.save(st.lists[i]) }))
                        if !l.fixedSlots {
                            Button { st.lists[i].items.remove(at: j); SelectionLists.save(st.lists[i]) } label: { Image(systemName: "minus.circle") }
                                .buttonStyle(.borderless)
                        }
                    }
                }
            }
            HStack {
                if !l.fixedSlots {
                    Button("Eintrag hinzufügen") { st.lists[i].items.append(""); SelectionLists.save(st.lists[i]) }
                        .disabled(l.items.count >= l.maxCount)
                }
                Spacer()
                Button("Wie im Gerät") { SelectionLists.reset(l.id); lists = SelectionLists.load() }
            }
        }
    }
}
