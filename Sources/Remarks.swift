import SwiftUI
import UniformTypeIdentifiers

/// Bemerkungen mit Überschrift, Text und Bild
struct Remark: Codable, Identifiable, Hashable {
    var id = UUID()
    var title = ""
    var text = ""
    var image = ""      // Dateiname im Bilderordner der App
}

enum Remarks {
    static var imageDir: URL {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Pruefprotokoll/Bilder", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    static func list(_ n: Node) -> [Remark] {
        guard let s = n.props["bemerkungen"], let d = s.data(using: .utf8),
              let r = try? JSONDecoder().decode([Remark].self, from: d) else { return [] }
        return r
    }

    static func encode(_ r: [Remark]) -> String? {
        guard !r.isEmpty, let d = try? JSONEncoder().encode(r) else { return nil }
        return String(decoding: d, as: UTF8.self)
    }

    static func imageURL(_ r: Remark) -> URL? { r.image.isEmpty ? nil : imageDir.appendingPathComponent(r.image) }

    /// Bild in den Bilderordner der App kopieren (damit es nicht verloren geht)
    static func importImage(_ url: URL) -> String? {
        let name = UUID().uuidString + "." + (url.pathExtension.isEmpty ? "jpg" : url.pathExtension.lowercased())
        do { try FileManager.default.copyItem(at: url, to: imageDir.appendingPathComponent(name)); return name } catch { return nil }
    }
}

struct RemarksPane: View {
    @EnvironmentObject var store: Store
    let id: UUID

    var body: some View {
        let items = store.node(id).map { Remarks.list($0) } ?? []
        VStack(spacing: 0) {
            HStack {
                Text("Bemerkungen (mit Bild)").font(.system(size: 12, weight: .semibold))
                Spacer()
                Button("Neue Bemerkung") { change { $0.append(Remark(title: "Bemerkung \($0.count + 1)")) } }
            }
            .controlSize(.small)
            .padding(.horizontal, 8).frame(height: 28)
            .background(Color(nsColor: .controlBackgroundColor))
            .overlay(alignment: .bottom) { Divider() }
            ForEach(Array(items.enumerated()), id: \.element.id) { i, r in
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        TextField("Überschrift", text: binding(i, \.title)).textFieldStyle(.roundedBorder)
                        TextField("Text", text: binding(i, \.text), axis: .vertical).textFieldStyle(.roundedBorder).lineLimit(2...5)
                        HStack {
                            Button("Bild wählen …") {
                                let p = NSOpenPanel(); p.allowedContentTypes = [.image]
                                if p.runModal() == .OK, let u = p.url, let name = Remarks.importImage(u) {
                                    change { $0[i].image = name }
                                }
                            }
                            if !r.image.isEmpty { Button("Bild entfernen") { change { $0[i].image = "" } } }
                            Spacer()
                            Button(role: .destructive) { change { $0.remove(at: i) } } label: { Image(systemName: "trash") }
                                .buttonStyle(.borderless)
                        }
                        .controlSize(.small)
                    }
                    if let u = Remarks.imageURL(r), let img = NSImage(contentsOf: u) {
                        Image(nsImage: img).resizable().scaledToFit().frame(width: 120, height: 90)
                    }
                }
                .padding(8)
                .overlay(alignment: .bottom) { Divider().opacity(0.5) }
            }
            if items.isEmpty {
                Text("Keine Bemerkungen").foregroundStyle(.secondary).padding(8)
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color(nsColor: .separatorColor)))
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
    }

    private func change(_ f: (inout [Remark]) -> Void) {
        store.update(id) { n in
            var r = Remarks.list(n)
            f(&r)
            n.props["bemerkungen"] = Remarks.encode(r)
        }
    }

    private func binding(_ i: Int, _ kp: WritableKeyPath<Remark, String>) -> Binding<String> {
        Binding(get: { store.node(id).map { Remarks.list($0) }.flatMap { i < $0.count ? $0[i][keyPath: kp] : nil } ?? "" },
                set: { v in change { if i < $0.count { $0[i][keyPath: kp] = v } } })
    }
}
