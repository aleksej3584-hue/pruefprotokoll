import SwiftUI
import AppKit
import UniformTypeIdentifiers

final class UIState: ObservableObject {
    /// Verlauf für „Zurück“
    @Published var history: [UUID] = []
    private var goingBack = false
    @Published var selection: UUID? {
        didSet {
            guard !goingBack, let old = oldValue, old != selection else { return }
            history.append(old)
            if history.count > 100 { history.removeFirst() }
        }
    }

    func back(exists: (UUID) -> Bool) {
        while let last = history.popLast() {
            if exists(last) { goingBack = true; selection = last; goingBack = false; return }
        }
        goingBack = true; selection = nil; goingBack = false
    }
    @Published var confirmDelete = false
    @Published var tab = 0
    @Published var showDevice = false
    @Published var search = ""
    @Published var pendingUpload: UUID?
}

/// Suche im Explorer: Knoten, deren Name, Identnummer oder Felder den Text enthalten (mit ihren Vorfahren)
func filterTree(_ nodes: [Node], _ q: String) -> [Node] {
    let q = q.trimmingCharacters(in: .whitespaces).lowercased()
    guard !q.isEmpty else { return nodes }
    return nodes.compactMap { n in
        let hit = n.name.lowercased().contains(q) || n.props.contains { !$0.key.hasPrefix("etc.") && $0.value.lowercased().contains(q) }
        let kids = filterTree(n.children, q)
        if hit || !kids.isEmpty { var c = n; c.children = hit && kids.isEmpty ? n.children : kids; return c }
        return nil
    }
}

@main
struct PruefprotokollApp: App {
    @StateObject private var store = Store()
    @StateObject private var ui = UIState()
    @StateObject private var device = DeviceModel()

    var body: some Scene {
        Window("Prüfprotokoll", id: "main") {
            MainView()
                .environmentObject(store)
                .environmentObject(ui)
                .sheet(isPresented: $ui.showDevice) {
                    DeviceView(model: device).environmentObject(store).environmentObject(ui)
                }
                .frame(minWidth: 1000, minHeight: 640)
                .tint(Color.brand)
        }
        .defaultSize(width: 1320, height: 860)
        .windowToolbarStyle(.unified)
        Settings { SettingsView() }
        .commands {
            ImportFromDevicesCommands()
            CommandGroup(replacing: .newItem) {
                Button("Neuer Kunde") { ui.selection = store.add(.kunde, to: nil) }
                    .keyboardShortcut("n")
            }
            CommandGroup(after: .importExport) {
                Button("ETC-Datei importieren …") { importETC(store, ui) }
                    .keyboardShortcut("o")
                Button("ETC-Datei exportieren (markierter Kunde) …") {
                    if let id = ui.selection, let c = customer(of: id) { exportETC([c]) }
                }
                .disabled(ui.selection == nil)
                Button("ETC-Datei exportieren (alle Kunden) …") {
                    exportETC(store.roots.filter { $0.kind == .kunde })
                }
                Divider()
                Button("Datenbank exportieren …") { exportDB(store) }
                Button("Datenbank importieren …") { importDB(store) }
            }
            CommandMenu("Bearbeiten Struktur") {
                Button("Duplizieren") {
                    if let id = ui.selection { ui.selection = store.duplicate(id, clearMeasurements: false) }
                }
                .keyboardShortcut("d")
                Button("Duplizieren ohne Messwerte") {
                    if let id = ui.selection { ui.selection = store.duplicate(id, clearMeasurements: true) }
                }
                Divider()
                Button("Löschen …") { if ui.selection != nil { ui.confirmDelete = true } }
                    .keyboardShortcut(.delete, modifiers: .command)
            }
            CommandGroup(before: .sidebar) {
                Button("Zurück") { ui.back { store.node($0) != nil } }
                    .keyboardShortcut("[", modifiers: .command)
                    .disabled(ui.selection == nil)
                Button("Eine Ebene höher") { if let id = ui.selection { ui.selection = store.ancestors(of: id).last?.id } }
                    .keyboardShortcut(.upArrow, modifiers: .command)
                    .disabled(ui.selection == nil)
                Button("Startseite") { ui.selection = nil }
                    .keyboardShortcut("0", modifiers: .command)
                Divider()
            }
            CommandMenu("Gerät") {
                Button("Prüfgerät …") { ui.showDevice = true }
                    .keyboardShortcut("g")
                Divider()
                Button("Transfer-Ordner im Finder zeigen") {
                    try? FileManager.default.createDirectory(at: DeviceSync.baseDir, withIntermediateDirectories: true)
                    NSWorkspace.shared.open(DeviceSync.baseDir)
                }
            }
            CommandMenu("Protokoll") {
                Button("Prüfprotokoll als PDF …") {
                    if let c = customer(of: ui.selection) { exportPDF(c) }
                }
                .keyboardShortcut("p")
                .disabled(ui.selection == nil)
                Button("Barcodeliste als PDF …") {
                    if let c = customer(of: ui.selection) { exportBarcodes(c) }
                }
                .disabled(ui.selection == nil)
                Button("Messwerte als CSV (Excel) …") {
                    if let c = customer(of: ui.selection) { exportCSV(c) }
                }
                .disabled(ui.selection == nil)
                Divider()
                Button("Kompaktes Protokoll als PDF …") {
                    if let c = customer(of: ui.selection) { exportCompactPDF(c) }
                }
                .disabled(ui.selection == nil)
            }
        }
    }

    @MainActor private func customer(of id: UUID?) -> Node? {
        guard let id else { return nil }
        return (store.ancestors(of: id) + [store.node(id)].compactMap { $0 }).first { $0.kind == .kunde }
    }
}

// MARK: - Aktionen

@MainActor func exportDB(_ store: Store) {
    let panel = NSSavePanel()
    panel.allowedContentTypes = [.json]
    panel.nameFieldStringValue = "Pruefprotokoll-Datenbank.json"
    if panel.runModal() == .OK, let url = panel.url {
        do { try store.exportDatabase(to: url) } catch { showError("Export fehlgeschlagen: \(error.localizedDescription)") }
    }
}

@MainActor func importDB(_ store: Store) {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.json]
    if panel.runModal() == .OK, let url = panel.url {
        do { try store.importDatabase(from: url) } catch { showError("Import fehlgeschlagen: \(error.localizedDescription)") }
    }
}

@MainActor func importETC(_ store: Store, _ ui: UIState) {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [UTType(filenameExtension: "etc") ?? .xml, .xml]
    panel.allowsOtherFileTypes = true
    panel.message = "ETC-Datei (.etc) oder Gerätedaten (.xml aus dem ETC-Ordner Transfer) auswählen"
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do {
        let r = try store.importETC(from: url)
        ui.selection = store.roots.last?.id
        let a = NSAlert()
        a.messageText = "Import erfolgreich"
        a.informativeText = "\(r.count) Kunde(n) aus „\(url.lastPathComponent)“ (\(r.device)) importiert."
        a.runModal()
    } catch {
        showError("Import fehlgeschlagen: \(error.localizedDescription)")
    }
}

@MainActor func exportETC(_ customers: [Node]) {
    guard !customers.isEmpty else { showError("Keine Kunden zum Exportieren vorhanden."); return }
    let panel = NSSavePanel()
    panel.allowedContentTypes = [UTType(filenameExtension: "etc") ?? .xml]
    panel.nameFieldStringValue = customers.count == 1 ? "\(customers[0].name).etc" : "Datenbank.etc"
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do { try ETCFormat.write(customers: customers, to: url) } catch {
        showError("Export fehlgeschlagen: \(error.localizedDescription)")
    }
}

@MainActor func exportPDF(_ customer: Node) {
    // ETC-Protokoll nur mit installierter ETC-Berichtsvorlage; sonst klar ablehnen und das eigene Layout anbieten
    var useETC = ETCReport.available
    if !useETC {
        let a = NSAlert()
        a.messageText = "ETC-Protokoll nicht möglich"
        a.informativeText = ETCLayout.missingMessage
        a.addButton(withTitle: "Eigenes Layout verwenden")
        a.addButton(withTitle: "Abbrechen")
        guard a.runModal() == .alertFirstButtonReturn else { return }
        useETC = false
    }
    let panel = NSSavePanel()
    panel.allowedContentTypes = [.pdf]
    panel.nameFieldStringValue = "Prüfprotokoll \(customer.name).pdf"
    guard panel.runModal() == .OK, let url = panel.url else { return }
    if useETC ? ETCReport.writePDF(customer, to: url) : ProtocolReport.writePDF(customer, to: url) {
        NSWorkspace.shared.open(url)
    } else {
        showError("PDF konnte nicht erstellt werden.")
    }
}

@MainActor func exportBarcodes(_ customer: Node) {
    let panel = NSSavePanel()
    panel.allowedContentTypes = [.pdf]
    panel.nameFieldStringValue = "Barcodeliste \(customer.name).pdf"
    guard panel.runModal() == .OK, let url = panel.url else { return }
    if BarcodeList.writePDF(customer, to: url) { NSWorkspace.shared.open(url) } else { showError("PDF konnte nicht erstellt werden.") }
}

@MainActor func exportCSV(_ customer: Node) {
    let panel = NSSavePanel()
    panel.allowedContentTypes = [.commaSeparatedText]
    panel.nameFieldStringValue = "Messwerte \(customer.name).csv"
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do { try CSVExport.write(customer, to: url); NSWorkspace.shared.open(url) }
    catch { showError("Export fehlgeschlagen: \(error.localizedDescription)") }
}

@MainActor func exportCompactPDF(_ customer: Node) {
    let panel = NSSavePanel()
    panel.allowedContentTypes = [.pdf]
    panel.nameFieldStringValue = "Kurzprotokoll \(customer.name).pdf"
    guard panel.runModal() == .OK, let url = panel.url else { return }
    if Report.writePDF(html: Report.html(for: customer), to: url) { NSWorkspace.shared.open(url) }
    else { showError("PDF konnte nicht erstellt werden.") }
}

@MainActor func showError(_ text: String) {
    let a = NSAlert()
    a.messageText = text
    a.runModal()
}

