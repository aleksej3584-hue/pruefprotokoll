import Foundation

/// Besichtigung, Erprobung und Protokollierung nach DIN VDE 0100-600 (Kundenebene)
enum Checklist: String, CaseIterable, Identifiable {
    case besichtigung, erprobung, protokollierung
    var id: String { rawValue }

    var title: String {
        switch self {
        case .besichtigung: return "Besichtigung"
        case .erprobung: return "Erprobung"
        case .protokollierung: return "Protokollierung"
        }
    }

    var items: [String] {
        switch self {
        case .besichtigung:
            // Prüfpunkte der Besichtigung nach DIN VDE 0100-600
            return ["Schutz gegen direktes Berühren", "Brandschottung", "Leiter (Strombelastbarkeit / Spannungsfall)",
                    "Zugänglichkeit", "Zusätzlicher (örtlicher) Potentialausgleich", "Wärmeerzeugende Betriebsmittel",
                    "Betriebsmittel", "Auswahl Betriebsmittel (äußere Einflüsse)", "Kennzeichnung Stromkreise",
                    "Kennzeichnung Sicherungen", "Kennzeichnung Schalter", "Kennzeichnung Klemmen / Leiterverbindungen",
                    "Kennzeichnung N- und PE-Leiter", "Schutz und Überwachungseinheiten",
                    "Querschnitt der Schutz- / Erdungs- / PA-Leiter", "Sicherheitseinrichtungen",
                    "Trenn- und Schalteinrichtungen", "Vollständige Dokumentation", "Schutzisolierung", "Schutztrennung",
                    "Kleinspannung mit sicherer Trennung", "Gebäudesystemtechnik - Anordnung Buskomponente",
                    "Gebäudesystemtechnik - Leitungsverlegung", "Gebäudesystemtechnik - Leitungslängen",
                    "Gebäudesystemtechnik - Zielbezeichnung"]
        case .erprobung:
            return ["Funktionsprüfung der elektrischen Anlage", "Rechtsdrehfeld der Steckdosen", "Spannungsfestigkeit",
                    "Spannungspolarität", "Drehrichtung der Motoren", "Funktionsprüfung der Gebäudesystemtechnik",
                    "Funktion RCD Schutzschalter", "Zähleranlauf"]
        case .protokollierung:
            return ["Schaltungsunterlagen übergeben", "EIB-Lastenheft und Dokumentation übergeben",
                    "Prüfergebnis mängelfrei", "Prüfplakette im Stromkreisverteiler eingeklebt",
                    "Anlage entspricht den anerkannten Regeln der Elektrotechnik"]
        }
    }

    var choices: [String] {
        self == .protokollierung ? ["ja", "nein"] : ["i.O.", "n.i.O.", "entfällt"]
    }

    static func key(_ list: Checklist, _ item: String) -> String { "chk.\(list.rawValue)|\(item)" }
}
