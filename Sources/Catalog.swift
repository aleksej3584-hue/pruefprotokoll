import Foundation

/// Auswahlwerte, wie sie in Deutschland in der Elektroinstallation vorkommen.
/// Werte, die der PROFITEST in seinen festen Listen kennt, stehen in dessen Schreibweise.
enum Catalog {
    static let leitungsarten = [
        // Installationsleitungen
        "NYM-J", "NYM-O", "NYM(N)", "NYIF-J", "NYIFY-J", "NHXMH-J", "NHXMH-O", "NYM-J (Erdkabel ungeeignet)",
        // Kabel
        "NYY-J", "NYY-O", "NYCWY", "NYCY", "NAYY-J", "NAYY-O", "NAYCWY", "NA2XY", "N2XY", "N2XH-J", "N2XCH",
        "NHXH-J E30", "NHXH-J E90", "(N)HXH-J", "2XFGY",
        // Aderleitungen
        "H07V-U", "H07V-R", "H07V-K", "H05V-U", "H05V-K", "H07Z-K", "H07Z1-K", "H07V2-K",
        // flexible Leitungen
        "H03VV-F", "H05VV-F", "H05RR-F", "H05RN-F", "H07RN-F", "H07BQ-F", "H05BQ-F", "H05SJ-K", "H07ZZ-F",
        "NSSHÖU", "NSHTÖU", "Ölflex Classic 110", "Ölflex Classic 110 CY", "Ölflex Robust", "ÖLFLEX FD",
        "LiYY", "LiYCY", "J-Y(St)Y", "JE-Y(St)Y", "Cat.7 S/FTP",
        // Solar / Ladeinfrastruktur
        "H1Z2Z2-K", "PV1-F", "EV Ladekabel Mode 3",
        "UNBEK.",
    ]

    static let querschnitte = ["0,5", "0,75", "1,0", "1,5", "2,5", "4,0", "6,0", "10", "16", "25", "35", "50", "70",
                               "95", "120", "150", "185", "240", "300", "400"]

    static let adern = ["1", "2", "3", "4", "5", "7", "10", "12", "14", "19", "24", "30", "37", "61"]

    /// Leitungsschutz: Gerätenamen (B/L, C/G …) und gängige Sicherungen
    static let charakteristik = [
        "B/L", "C/G", "D", "K", "Z", "E", "A", "H",
        "gL/gG <0.2s", "gL/gG <0.4s", "gL/gG <1s", "gL/gG <5s",
        "NH gG <0.4s", "NH gG <5s", "NEOZED D0 gG <0.4s", "NEOZED D0 gG <5s", "DIAZED D gG <0.4s", "DIAZED D gG <5s",
        "aM (Motorschutz)", "gR (Halbleiter)", "Motorschutzschalter", "SLS (selektiver HLS)",
        "1.6", "3.5", "13",
    ]

    static let nennstrom = ["0,5", "1,0", "1,6", "2,0", "3,0", "4,0", "6,0", "8,0", "10", "13", "16", "20", "25", "32",
                            "35", "40", "50", "63", "80", "100", "125", "160", "200", "224", "250", "315", "355", "400",
                            "500", "630"]

    static let rcdTyp = ["AC", "A", "F", "B", "B+", "EV", "MI", "A-EV", "A SI", "F SI"]
    static let rcdIdn = ["6", "10", "30", "100", "300", "500", "1000"]
    static let rcdIn = ["6", "10", "13", "16", "20", "25", "32", "40", "63", "80", "100", "125"]
    static let rcdArt = ["RCD", "RCD Selektiv", "G/R (VSK)", "SRCD", "PRCD-S", "PRCD-K", "RCBO", "RCBO Selektiv",
                         "AFDD + RCBO", "RCMB", "RDC-DD"]
    static let rcdPole = ["2", "4"]

    static let netzformen = ["TN-C-S", "TN-S", "TN-C", "TT", "IT"]
    static let spannungen = ["230", "400", "230/400", "500", "690", "24", "42", "110"]

    static let betriebsmittel = NodeKind.betriebsmittelTypen + [
        "CEE-Steckdose 16A", "CEE-Steckdose 32A", "CEE-Steckdose 63A", "Herd", "Kochfeld", "Backofen",
        "Geschirrspüler", "Waschmaschine", "Trockner", "Durchlauferhitzer", "Boiler", "Wärmepumpe", "Klimagerät",
        "Wallbox", "PV-Wechselrichter", "Batteriespeicher", "Rauchmelder", "Außenleuchte", "Unterverteiler",
        "Motor", "Pumpe", "Lüfter", "Heizung", "Rollladenmotor", "Torantrieb", "Netzwerkschrank", "Sonstiges",
    ]

    static let pruefgruende = ["Neuanlage", "Erweiterung", "Änderung", "Instandsetzung", "Wiederholung / E-Check",
                               "DIN VDE 0105-100", "DIN VDE 0100-600", "DIN VDE 0829 / EN 50090", "DGUV Vorschrift 3",
                               "Wiederholungsprüfung DGUV V3", "Übergabe an Betreiber", "Sonstiges"]

    // MARK: Abgleich mit den Listen im Prüfgerät

    /// Wert so umschreiben, wie ihn das Gerät in seiner Liste führt (Zahlen gleichsetzen, bekannte Namen umsetzen)
    static func deviceText(_ value: String, in deviceItems: [String], unit: String = "") -> String? {
        let v = value.trimmingCharacters(in: .whitespaces)
        if deviceItems.contains(v) { return v }
        let aliases: [String: String] = [
            "B": "B/L", "L": "B/L", "C": "C/G", "G": "C/G",
            "NH gG <0.4s": "gL/gG <0.4s", "NH gG <5s": "gL/gG <5s",
            "NEOZED D0 gG <0.4s": "gL/gG <0.4s", "NEOZED D0 gG <5s": "gL/gG <5s",
            "DIAZED D gG <0.4s": "gL/gG <0.4s", "DIAZED D gG <5s": "gL/gG <5s",
            "gG": "gL/gG <5s", "gL": "gL/gG <5s", "RCD S": "RCD Selektiv", "S": "RCD Selektiv",
            // FI-Werte, die das Gerät nicht speichern kann, auf den nächsten Gerätewert
            "A SI": "A", "F SI": "F", "A-EV": "A", "RCBO Selektiv": "RCBO", "AFDD + RCBO": "RCBO",
        ]
        if let a = aliases[v], deviceItems.contains(a) { return a }
        // Zahlen vergleichen: "6" = "6.0A", "4" = "4.0", "30" = "30mA"
        func number(_ s: String) -> Double? {
            Double(s.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: CharacterSet(charactersIn: "0123456789.").inverted))
        }
        if let n = number(v) {
            if let hit = deviceItems.first(where: { number($0) == n }) { return hit }
        }
        return nil
    }

    /// Gerätelisten, gegen die geprüft wird (Listennummer im Gerät, Attribut in der Sendedatei)
    static let checks: [(tag: String, attr: String, list: String, label: String)] = [
        ("CIRCUIT", "characteristic", "8", "LS / Sicherung"),
        ("CIRCUIT", "nominalcurrent", "7", "Nennstrom Stromkreis"),
        ("CIRCUIT", "crosssection", "10", "Querschnitt"),
        ("CIRCUIT", "numberofconduction", "11", "Leiteranzahl"),
        ("CIRCUIT", "typeofconduction", "9", "Leitungsart"),
        ("RCD", "type", "3", "FI-Typ"),
        ("RCD", "nominalfaultcurrent", "0", "IΔN"),
        ("RCD", "nominalcurrent", "2", "FI-Nennstrom"),
        ("RCD", "characteristic", "1", "FI-Art"),
        ("ELECTRICALEQUIPMENT", "type", "46", "Betriebsmittel"),
        ("ELECTRICALEQUIPMENT", "typeofconduction", "9", "Leitungsart"),
        ("ELECTRICALEQUIPMENT", "crosssection", "10", "Querschnitt"),
        ("ELECTRICALEQUIPMENT", "numberofconduction", "11", "Leiteranzahl"),
    ]

    /// Listen mit reinem Text: fehlende Einträge darf die App beim Senden ergänzen
    static let extendable: Set<String> = ["9", "46", "10", "11", "0"]
}
