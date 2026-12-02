import Foundation
import IOKit
import IOKit.serial
import IOKit.usb

/// Verbindung zum PROFITEST über die virtuelle serielle USB-Schnittstelle.
/// macOS bringt die Treiber (CDC-ACM bzw. FTDI) bereits mit; das Gerät erscheint als /dev/cu.usbmodem… bzw. /dev/cu.usbserial….
///
/// Ablauf (eigene Umsetzung, siehe docs/Profitest-Schnittstelle.md):
/// - jede Zeile endet mit "\n", Zeichensatz Windows-1252
/// - Antworten: "<Fehlercode>;<Wert>", 0 = OK
/// - XML-Abfragen: erste Zeile Status, dann XML bis zur Zeile "</PROFITEST_M>"
/// - Datenbank senden: "XML:SET:DATABASE\r", dann Datei zeilenweise (getrimmt), letzte Zeile "</PROFITEST_M>"
final class DeviceLink {
    struct Port: Identifiable, Hashable {
        let path: String
        let name: String
        let vendor: Int
        let product: Int
        var id: String { path }
        var isGossen: Bool { vendor == 0x1CD7 || vendor == 0x1C7D }
    }

    struct Ident {
        var manufacturer = "", type = "", orderno = "", serialno = "", firmware = "", hardware = ""
        var calibdate = "", recalibdate = "", adjustmentdate = "", protocolVersion = ""
        var date = "", time = ""
        var summary: String { "\(type) · Serien-Nr. \(serialno) · FW \(firmware)" }
    }

    enum LinkError: LocalizedError {
        case open(String), timeout(String), device(String, String), io(String)
        var errorDescription: String? {
            switch self {
            case .open(let s): return "Schnittstelle konnte nicht geöffnet werden: \(s)"
            case .timeout(let c): return "Keine Antwort vom Prüfgerät (\(c)). Ist das Gerät eingeschaltet und im Hauptmenü?"
            case .device(let code, let c): return "Prüfgerät meldet Fehler \(code) (\(DeviceLink.errorText(code))) bei \(c)"
            case .io(let s): return "Übertragungsfehler: \(s)"
            }
        }
    }

    static let xmlEnd = "</PROFITEST_M>"
    /// Befehle, die nie gesendet werden dürfen (Gerät könnte unbrauchbar werden oder Daten verlieren)
    static let forbidden = ["SYS:RESET", "SYS:INIT", "DATABASE:DELETE", "IDN:SET", "UPD:", "FLASHER:", "CONFIG:LOAD",
                            "SYS:FACTORY", "FSXML:VOLUME:FORMAT", "FSXML:FILE:REMOVE", "FSXML:DIR:REMOVE"]

    static func errorText(_ code: String) -> String {
        switch code {
        case "200": return "Befehl unbekannt"
        case "201": return "falsche Parameteranzahl"
        case "202": return "Parameter außerhalb des Bereichs"
        case "203": return "nicht vorhanden"
        case "300", "401": return "Daten nicht verfügbar"
        case "301": return "Messung nicht gestartet"
        case "302": return "Messung läuft nicht mehr"
        case "303": return "Messung läuft noch"
        case "305": return "Werte außerhalb des Bereichs"
        case "306": return "Fehler Differenzstrom"
        case "307": return "Spannung an der Sonde"
        case "308": return "Kurzschlussstrom zu hoch"
        case "309": return "Messteil braucht Versorgung"
        case "310": return "Kontaktfläche nicht berührt"
        case "311": return "Kurzschlussstrom nicht erfolgreich"
        case "312": return "Spannung am PE"
        case "313": return "Sondenerkennung fehlgeschlagen"
        case "314": return "Sicherung defekt"
        case "304": return "Zugriff verweigert"
        case "400": return "interne Funktion antwortet nicht"
        case "402": return "Funktion konnte nicht ausgeführt werden"
        case "403": return "nicht erlaubt"
        case "404": return "nicht initialisiert"
        case "500", "501", "502", "504": return "allgemeiner Gerätefehler"
        default: return "unbekannt"
        }
    }

    // MARK: Schnittstellen finden

    static func ports() -> [Port] {
        var result: [Port] = []
        let matching = IOServiceMatching(kIOSerialBSDServiceValue) as NSMutableDictionary
        matching[kIOSerialBSDTypeKey] = kIOSerialBSDAllTypes
        var iter: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iter) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iter) }
        while case let service = IOIteratorNext(iter), service != 0 {
            defer { IOObjectRelease(service) }
            guard let path = IORegistryEntryCreateCFProperty(service, kIOCalloutDeviceKey as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? String else { continue }
            guard path.contains("usbmodem") || path.contains("usbserial") else { continue }
            func prop(_ key: String) -> Any? {
                IORegistryEntrySearchCFProperty(service, kIOServicePlane, key as CFString, kCFAllocatorDefault,
                                                IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents))
            }
            let vendor = (prop("idVendor") as? NSNumber)?.intValue ?? 0
            let product = (prop("idProduct") as? NSNumber)?.intValue ?? 0
            let name = (prop("USB Product Name") as? String) ?? (prop("kUSBProductString") as? String) ?? path
            result.append(Port(path: path, name: name, vendor: vendor, product: product))
        }
        return result.sorted { ($0.isGossen ? 0 : 1, $0.path) < ($1.isGossen ? 0 : 1, $1.path) }
    }

    static func deviceName(_ p: Port) -> String {
        switch (p.vendor, p.product) {
        case (0x1CD7, 0x0108), (0x1CD7, 0x0100), (0x1C7D, 0x0100): return "PROFITEST M (MBASE/MTECH/MPRO/MXTRA)"
        case (0x1CD7, 0x0116): return "PROFITEST INTRO"
        case (0x1CD7, 0x0117): return "PROFITEST PRIME"
        case (0x1CD7, 0x0112): return "SECUTEST SI+"
        case (0x1CD7, 0x0504): return "SECUSTORE"
        default: return p.name
        }
    }

    // MARK: Öffnen / Schließen

    private var fd: Int32 = -1
    private var buffer = Data()
    let path: String
    var log: ((String) -> Void)?

    init(path: String) { self.path = path }
    deinit { close() }

    func open() throws {
        fd = Darwin.open(path, O_RDWR | O_NOCTTY | O_NONBLOCK)
        guard fd >= 0 else { throw LinkError.open(String(cString: strerror(errno))) }
        _ = ioctl(fd, TIOCEXCL)
        var t = termios()
        tcgetattr(fd, &t)
        cfmakeraw(&t)
        t.c_cflag |= tcflag_t(CLOCAL | CREAD | CS8)
        t.c_cflag &= ~tcflag_t(PARENB | CSTOPB | CRTSCTS)
        t.c_iflag &= ~tcflag_t(IXON | IXOFF | IXANY)
        // 9600 Baud, 8N1, kein Handshake
        cfsetspeed(&t, speed_t(B9600))
        guard tcsetattr(fd, TCSANOW, &t) == 0 else { throw LinkError.open("tcsetattr") }
        tcflush(fd, TCIOFLUSH)
        buffer.removeAll()
    }

    func close() {
        if fd >= 0 { Darwin.close(fd); fd = -1 }
    }

    // MARK: Senden / Empfangen

    private func writeRaw(_ s: String) throws {
        let data = s.data(using: .windowsCP1252, allowLossyConversion: true) ?? Data(s.utf8)
        var off = 0
        let deadline = Date().addingTimeInterval(15)
        try data.withUnsafeBytes { (p: UnsafeRawBufferPointer) in
            while off < data.count {
                let n = Darwin.write(fd, p.baseAddress! + off, data.count - off)
                if n > 0 { off += n; continue }
                if n < 0 && errno != EAGAIN { throw LinkError.io(String(cString: strerror(errno))) }
                if Date() > deadline { throw LinkError.timeout("Schreiben") }
                usleep(2000)
            }
        }
    }

    func sendLine(_ s: String) throws {
        let upper = s.uppercased()
        if DeviceLink.forbidden.contains(where: { upper.hasPrefix($0) }) {
            throw LinkError.io("Befehl \(s) ist gesperrt")
        }
        log?("→ \(s)")
        try writeRaw(s + "\n")
    }

    func readLine(timeout: TimeInterval = 15, context: String = "") throws -> String {
        let deadline = Date().addingTimeInterval(timeout)
        var chunk = [UInt8](repeating: 0, count: 4096)
        while true {
            if let i = buffer.firstIndex(of: 0x0A) {
                var line = buffer[buffer.startIndex..<i]
                buffer.removeSubrange(buffer.startIndex...i)
                if line.last == 0x0D { line = line.dropLast() }
                return String(data: line, encoding: .windowsCP1252) ?? String(decoding: line, as: UTF8.self)
            }
            let n = Darwin.read(fd, &chunk, chunk.count)
            if n > 0 { buffer.append(contentsOf: chunk[0..<n]); continue }
            if n < 0 && errno != EAGAIN { throw LinkError.io(String(cString: strerror(errno))) }
            if Date() > deadline { throw LinkError.timeout(context) }
            usleep(5000)
        }
    }

    /// Einzelbefehl mit Antwort "0;Wert"
    func query(_ cmd: String, timeout: TimeInterval = 5) throws -> String {
        try sendLine(cmd)
        let answer = try readLine(timeout: timeout, context: cmd)
        log?("← \(answer)")
        let parts = answer.split(separator: ";", maxSplits: 1, omittingEmptySubsequences: false)
        let code = parts.first.map(String.init)?.trimmingCharacters(in: .whitespaces) ?? ""
        guard code == "0" else { throw LinkError.device(code, cmd) }
        return parts.count > 1 ? String(parts[1]) : ""
    }

    /// XML-Abfrage: Statuszeile, dann Zeilen bis "</PROFITEST_M>"
    func receiveXML(_ cmd: String, progress: ((Int) -> Void)? = nil) throws -> String {
        try sendLine(cmd)
        var lines: [String] = []
        // erste Zeile ist die Quittung und wird verworfen
        let first = try readLine(timeout: 15, context: cmd)
        log?("← \(first.prefix(40))")
        if first.hasPrefix("<") { lines.append(first) }
        else if let code = first.split(separator: ";").first.map(String.init)?.trimmingCharacters(in: .whitespaces),
                let n = Int(code), n != 0 { throw LinkError.device(code, cmd) }
        while lines.last?.trimmingCharacters(in: .whitespaces).uppercased() != DeviceLink.xmlEnd.uppercased() {
            lines.append(try readLine(timeout: 15, context: cmd))
            if lines.count % 50 == 0 { progress?(lines.count) }
        }
        log?("← \(lines.count) Zeilen XML")
        return lines.joined(separator: "\r\n") + "\r\n"
    }

    /// Kennung lesen: 12 Abfragen in fester Reihenfolge, Fehler einzelner Abfragen werden übergangen
    func readIdent() throws -> Ident {
        wake()
        var i = Ident()
        _ = try? query("IDN:GET:INTERNORDERNO")
        i.manufacturer = (try? query("IDN:GET:MANUFACTURER")) ?? ""
        i.orderno = (try? query("IDN:GET:ORDERNO")) ?? ""
        i.type = (try? query("IDN:GET:TYPE")) ?? ""
        i.serialno = (try? query("IDN:GET:SERIALNO")) ?? ""
        i.firmware = (try? query("IDN:GET:FIRMWARE")) ?? ""
        i.hardware = (try? query("IDN:GET:HARDWARE")) ?? ""
        i.calibdate = (try? query("IDN:GET:CALIBDATE")) ?? ""
        i.protocolVersion = (try? query("IDN:GET:PROTOCOL")) ?? ""
        _ = try? query("IDN:GET:INTERNORDERNO")
        _ = try? query("IDN:GET:INTERNTYPE")
        i.recalibdate = (try? query("IDN:GET:RECALIBDATE")) ?? ""
        i.adjustmentdate = (try? query("IDN:GET:ADJUSTMENTDATE")) ?? ""
        _ = try? query("IDN:GET:XML")
        guard !i.type.isEmpty || !i.serialno.isEmpty else { throw LinkError.timeout("IDN:GET") }
        return i
    }

    /// Vor der Kennungsabfrage einmal „</PROFITEST_M>“ senden (beendet einen evtl. offenen XML-Empfang)
    /// und alles verwerfen, was das Gerät darauf antwortet
    func wake() {
        // „</PROFITEST_M>“ senden und eine Antwort lesen, bis zu 3 Versuche mit 1 s Pause
        for attempt in 1...2 {
            log?("→ </PROFITEST_M> (wecken\(attempt > 1 ? ", Versuch \(attempt)" : ""))")
            try? writeRaw(DeviceLink.xmlEnd + "\n")
            if let a = try? readLine(timeout: 1.5, context: "wecken") { log?("← \(a)"); break }
            usleep(500_000)
        }
        usleep(200_000)
        var chunk = [UInt8](repeating: 0, count: 4096)
        while Darwin.read(fd, &chunk, chunk.count) > 0 {}
        buffer.removeAll()
    }

    /// Datum/Uhrzeit des Geräts (nur für die Anzeige)
    func readClock() -> String {
        "\((try? query("SYS:GET:DATE")) ?? "") \((try? query("SYS:GET:TIME")) ?? "")"
    }

    /// „SYS:SET:TEXTMODE 1“ (Bezeichnungen statt Identnummern im Gerät anzeigen)
    func setTextMode(showIdent: Bool = false) throws {
        _ = try query("SYS:SET:TEXTMODE \(showIdent ? 0 : 1)")
    }

    /// Sprache abfragen (Antwort wird nicht weiter verwendet)
    func readCulture() -> String { (try? query("SYS:GET:CULTURE")) ?? "" }

    /// „XML:SET:DATABASE“ senden und Quittung prüfen
    func announceDatabaseTransfer() throws {
        _ = try query("XML:SET:DATABASE", timeout: 15)
    }

    /// Gewählten Eintrag der editierbaren Auswahllisten setzen
    func setSelectionIndex(list: String, index: String) throws {
        _ = try query("SLL:SET:SELECTEDINDEX \(list) \(index)")
    }

    /// Feste Anzahl Bytes lesen (z. B. Displayinhalt)
    func readBytes(_ count: Int, timeout: TimeInterval = 15) throws -> Data {
        let deadline = Date().addingTimeInterval(timeout)
        var chunk = [UInt8](repeating: 0, count: 4096)
        while buffer.count < count {
            let n = Darwin.read(fd, &chunk, chunk.count)
            if n > 0 { buffer.append(contentsOf: chunk[0..<n]); continue }
            if n < 0 && errno != EAGAIN { throw LinkError.io(String(cString: strerror(errno))) }
            if Date() > deadline { throw LinkError.timeout("Daten") }
            usleep(5000)
        }
        let out = buffer.prefix(count)
        buffer.removeFirst(count)
        return Data(out)
    }

    /// Datum und Uhrzeit des Geräts auf die Zeit des Mac setzen (JJJJ-MM-TT und hh:mm:ss)
    func setClock(_ date: Date = Date()) throws -> String {
        let d = DateFormatter(); d.dateFormat = "yyyy-MM-dd"; d.locale = Locale(identifier: "en_US_POSIX")
        let t = DateFormatter(); t.dateFormat = "HH:mm:ss"; t.locale = Locale(identifier: "en_US_POSIX")
        _ = try query("SYS:SET:DATE " + d.string(from: date))
        _ = try query("SYS:SET:TIME " + t.string(from: date))
        return "\((try? query("SYS:GET:DATE")) ?? "") \((try? query("SYS:GET:TIME")) ?? "")"
    }

    /// Displaybeleuchtung
    func setLight(_ on: Bool) throws { _ = try query(on ? "DSP:SET:LIGHT 1" : "DSP:SET:LIGHT 0") }

    /// Bildschirminhalt (128 × 128 Pixel, 1 Bit, spaltenweise in Bytes zu 8 Pixeln)
    func screen() throws -> [[Bool]] {
        try sendLine("DSP:GET:SCREEN")
        let raw = try readBytes(2048)
        _ = try? readLine(timeout: 2, context: "DSP:GET:SCREEN")
        var px = Array(repeating: Array(repeating: false, count: 128), count: 128)
        for page in 0..<16 {
            for x in 0..<128 {
                let b = raw[raw.startIndex + page * 128 + x]
                for bit in 0..<8 { px[page * 8 + bit][x] = (b >> bit) & 1 == 1 }
            }
        }
        return px
    }

    /// Sendedatei ans Gerät übertragen
    func sendDatabase(_ text: String, progress: ((Double) -> Void)? = nil) throws {
        let all = text.replacingOccurrences(of: "\r\n", with: "\n").split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .map { $0.hasPrefix("\u{FEFF}") ? String($0.dropFirst()) : $0 }
        guard let end = all.firstIndex(where: { $0.uppercased() == DeviceLink.xmlEnd.uppercased() }) else {
            throw LinkError.io("Sendedatei endet nicht mit \(DeviceLink.xmlEnd)")
        }
        // alle Zeilen bis einschließlich </PROFITEST_M>, nichts danach
        let lines = Array(all[...end])
        log?("→ XML:SET:DATABASE")
        try writeRaw("XML:SET:DATABASE\r\n")
        for (n, l) in lines.enumerated() {
            try writeRaw(l + "\n")
            if n % 20 == 0 { progress?(Double(n) / Double(lines.count)) }
        }
        progress?(1)
        log?("→ \(lines.count) Zeilen gesendet")
        // Noch einmal „</PROFITEST_M>“ senden, dann bis 20 s auf die Statuszeile warten.
        // „0“ = übernommen, „200“ = 1 s warten und erneut lesen (bis 3 Versuche)
        try? writeRaw(DeviceLink.xmlEnd + "\n")
        var tries200 = 0
        let deadline = Date().addingTimeInterval(20)
        while Date() < deadline {
            guard let answer = try? readLine(timeout: max(1, deadline.timeIntervalSinceNow), context: "Quittung") else { break }
            log?("← \(answer)")
            let code = answer.split(separator: ";").first.map(String.init)?.trimmingCharacters(in: .whitespaces) ?? ""
            if code == "0" { return }
            if code == "200" || code.isEmpty {
                tries200 += 1
                if tries200 >= 3 { break }
                usleep(1_000_000); continue
            }
            if Int(code) != nil { throw LinkError.device(code, "XML:SET:DATABASE") }
        }
        log?("Keine Quittung vom Gerät innerhalb von 20 s – bitte im Gerät prüfen, ob die Struktur angekommen ist.")
    }
}
