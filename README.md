# Prüfprotokoll

**Prüfprotokolle für elektrische Anlagen nach DIN VDE 0100-600 – nativ auf dem Mac, und jetzt auch für Windows.**
Mit Datenaustausch per USB zum Installationstester PROFITEST M.

![Startseite](docs/screenshots/startseite.png)

> **Inoffizielles Projekt.** Diese App ist nicht mit der Gossen Metrawatt GmbH verbunden, wird von ihr nicht
> unterstützt und enthält keinen Code oder keine Grafiken aus deren Software. Alle Marken- und Produktnamen
> gehören ihren jeweiligen Inhabern und werden nur zur Beschreibung der Kompatibilität genannt.

*English summary below.*

---

## Worum geht es?

Elektriker prüfen Anlagen nach DIN VDE 0100-600 (Erstprüfung) bzw. DIN VDE 0105-100 (Wiederholungsprüfung) und
müssen die Ergebnisse dokumentieren: Verteiler, Stromkreise, FI-Schalter (RCD), Isolationswiderstand,
Schleifenimpedanz, Auslösezeiten und so weiter.

Die Messgeräte der PROFITEST-M-Reihe speichern Struktur und Messwerte. Die zugehörige Hersteller-Software zum
Auslesen und Protokollieren gibt es **nur für Windows**. Auf dem Mac gibt es in diesem Bereich praktisch nichts
Bekanntes – wer einen Mac nutzt, braucht bisher eine Windows-VM oder einen zweiten Rechner.

**Prüfprotokoll** schließt diese Lücke: eine native macOS-App (SwiftUI), die die Struktur einer Anlage verwaltet,
Messwerte vom Prüfgerät holt, bewertet und daraus ein PDF-Protokoll erstellt.

## Funktionen

- **Struktur wie im Prüfgerät:** Kunde › Gebäude › Verteiler › RCD › Stromkreis › Betriebsmittel
- **Schnelleingabe am Verteiler:** Zuleitung, FI-Schalter und LS-Schalter in Tabellen, mit Auswahllisten
  (Leitungstyp, Querschnitt, Charakteristik, Nennstrom …)
- **Messwerte** von Hand oder vom Gerät: RLO, RISO, Zs/Ik, ZL-N, RE, Spannung, Drehfeld, IΔ, tA, UL
- **Bewertung** der Messwerte (Grenzwerte je Schutzorgan) mit Kennzeichnung von Mängeln
- **Besichtigung, Erprobung, Protokollierung** als Checklisten
- **PDF-Protokoll** mit eigenem Firmenlogo, Auftragnehmer, Messwerttabelle, Bemerkungen mit Bildern
  ([Beispiel als PDF](docs/beispiel-protokoll.pdf)); mit installierter ETC-Software auch im Aufbau des
  ETC-Protokolls (siehe [ETC-Protokoll und ETC-Messwerttabelle](#etc-protokoll-und-etc-messwerttabelle))
- **Verteiler-Prüfung:** eigenes Protokoll je Verteiler mit Kopfdaten, Netzform, Prüfanlass, Auftraggeber,
  Betreiber, Errichter, Messgeräten mit Kalibrierdatum, Prüfpunkten (Raum, Dokumentation, Verteilung, Kabel,
  Erproben, Messungen am Verteiler) mit i.O./n.i.O./n.v., Temperaturen und Strombelastung, RCD-Werten,
  automatischer Mängelliste (Einstufung H/M/W, Maßnahme), nächster Prüfung und Fotos (reinziehen, Fotos-Mediathek
  oder direkt vom iPhone, je Prüfpunkt zuordenbar). PDF wahlweise im **modernen** oder **klassischen** Layout,
  mit eigenem Briefkopf (Bilddatei); die Messwerte folgen als ETC-Messwerttabelle, falls ETC installiert ist
- **Datenaustausch mit dem PROFITEST M** über USB (siehe unten)
- **Import/Export** von Strukturdateien im `.etc`-Format und von Gerätedaten (XML)
- **Verteiler aus Foto oder Schaltplan:** wahlweise offline mit der Texterkennung von macOS, mit einem lokalen
  Modell über [Ollama](https://ollama.com) oder mit der Claude-API (eigener Schlüssel). Das Ergebnis ist immer nur
  ein Vorschlag und wird erst nach Prüfung übernommen.
- **Barcodeliste** (Code 39) der Identnummern als PDF, **CSV-Export** für Excel, Suche

## So sieht das Protokoll aus

| Seite 1: Anlage, Besichtigung, Erprobung | Seite 2: Unterschrift und Messwerte |
|---|---|
| ![Protokoll Seite 1](docs/screenshots/protokoll-seite1.png) | ![Protokoll Messwerte](docs/screenshots/protokoll-messwerte.png) |

## Prüfgerät

Unterstützt wird die **PROFITEST-M-Reihe** (MBASE, MTECH, MPRO, MXTRA) mit USB-Anschluss. macOS bringt den
nötigen Treiber mit, das Gerät erscheint als `/dev/cu.usbmodem…`.

| Funktion | Stand |
|---|---|
| Geräteinfo lesen, Struktur und Messwerte holen | am echten Gerät getestet |
| Struktur zum Gerät senden | am echten Gerät getestet |
| Uhr stellen, Displaybild, Auswahllisten, Prüfsequenzen | umgesetzt |
| Firmware-Update, andere Gerätefamilien | **bewusst nicht** unterstützt |

Sicherheit: Befehle, die das Gerät zurücksetzen, die Datenbank löschen oder Kalibrierdaten ändern, sind in der App
gesperrt. Vor jedem Senden wird der Gerätespeicher automatisch gesichert, weil das Gerät beim Empfang einer neuen
Struktur seine gespeicherten Messungen verliert.

Für „Struktur zum Gerät senden“ braucht die App derzeit eine vorhandene Sendedatei als Vorlage (z. B. aus einer
früheren Übertragung). Den Ordner einer bestehenden Windows-Installation kannst du so angeben:

```bash
defaults write local.pruefprotokoll etc.transfer "/Pfad/zu/Transfer/Profitest_M"
```

## ETC-Protokoll und ETC-Messwerttabelle

Wer die Windows-Software des Herstellers (ETC, „Electric Testing Center“) installiert hat, kann das Protokoll im
gewohnten ETC-Aufbau erzeugen; auch die Verteiler-Prüfung hängt dann die ETC-Messwerttabelle an. Das Layout dafür
(Positionen, Schriften, Rahmen) liest die App **zur Laufzeit** aus der Berichtsvorlage der installierten ETC
(`Protocol/Reports/de/report_Profitest_SII_*_de.rdlc`) und speichert es nur lokal zwischen
(`~/Library/Application Support/Pruefprotokoll/etc-layout.json`). Es ist bewusst nicht Teil dieses Projekts.

Den Ordner „Electric Testing Center“ (z. B. aus einer Windows-Installation, VM oder Kopie) trägst du unter
**Einstellungen › ETC-Software** ein. Ohne gefundene Vorlage lehnt die App das ETC-Protokoll mit einem Hinweis ab
und bietet das eigene Layout an; die Verteiler-Prüfung entsteht dann ohne ETC-Messwerttabelle.

## Installation

Es gibt noch keine fertig signierte App. Bauen geht schnell und braucht **kein Xcode**, nur die Command Line Tools:

```bash
xcode-select --install
```

```bash
git clone https://github.com/aleksej3584-hue/pruefprotokoll.git
```

```bash
cd pruefprotokoll && ./build.sh
```

Das Ergebnis liegt unter `build/Prüfprotokoll.app` und kann in den Programme-Ordner gezogen werden.
Voraussetzung: macOS 14 (Sonoma) oder neuer, Apple Silicon oder Intel.

Daten liegen unter `~/Library/Application Support/Pruefprotokoll/daten.json`. Zum Ausprobieren mit Beispieldaten:

```bash
PRUEF_DATA="$PWD/docs/demo-daten.json" "build/Prüfprotokoll.app/Contents/MacOS/Pruefprotokoll"
```

## Haftungsausschluss

Die App ist ein Hilfsmittel zur Dokumentation. Sie **ersetzt keine fachgerechte Prüfung** durch eine
Elektrofachkraft und keine eigene Bewertung der Messergebnisse. Nutzung auf eigenes Risiko, ohne Gewährleistung
(siehe [Lizenz](LICENSE)). Das Senden von Daten an ein Prüfgerät überschreibt dessen Speicher.

## Mitmachen

Fehlerberichte, Ideen und Pull Requests sind willkommen – siehe [CONTRIBUTING.md](CONTRIBUTING.md).
Besonders hilfreich: Tests mit anderen PROFITEST-Modellen und Firmware-Ständen.

## Windows-Version

Im Ordner [`windows/`](windows/) liegt die Windows-Version (Electron) mit denselben Funktionen, denselben PDFs und
demselben Datenformat wie am Mac: `daten.json` und der Ordner `Bilder` lassen sich einfach zwischen Mac und Windows
kopieren. Die fertige .exe gibt es unter [Releases](https://github.com/aleksej3584-hue/pruefprotokoll/releases) oder
unter **Actions › Windows-Build** als Artifact. Bauen, Datenpfade und Geräteanschluss: [windows/README.md](windows/README.md).

## Lizenz

[GNU GPL v3.0](LICENSE) – frei nutzbar, veränderbar und weitergebbar; Änderungen müssen ebenfalls offen bleiben.

---

## English summary

**Prüfprotokoll** is a native macOS app (SwiftUI) for documenting electrical installation tests according to the
German standard DIN VDE 0100-600. It manages the structure of an installation (customer › building › distribution
board › RCD › circuit), takes measurements by hand or via USB from a **PROFITEST M** installation tester, evaluates
them and produces a PDF test report. It also has a per-board inspection report ("Verteiler-Prüfung") with a
modern or classic layout. If the manufacturer's Windows software is installed, the app can read its report
template at runtime to produce the report in that layout; the template itself is not part of this project. The manufacturer's own software for these testers is Windows-only, and there
is practically nothing comparable for the Mac.

Build with `./build.sh` (Command Line Tools only, macOS 14+). A Windows version (Electron) with the same features
and data format lives in `windows/`. The user interface is German.

This is an **unofficial** project, not affiliated with or endorsed by Gossen Metrawatt GmbH. Trademarks belong to
their owners. It does not replace a proper inspection by a qualified electrician. Licensed under GPL-3.0.
