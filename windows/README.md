# Prüfprotokoll für Windows

Windows-Version der Mac-App „Prüfprotokoll“ (Anlagenprüfung nach DIN VDE 0100-600 / 0105-100 mit dem PROFITEST M).
Gleiche Funktionen, gleiche PDFs, gleiche Dateiformate wie am Mac.

## Benutzen

Die fertige .exe gibt es unter [Releases](https://github.com/aleksej3584-hue/pruefprotokoll/releases):
`Pruefprotokoll-<Version>-portable.exe` doppelklicken (keine Installation nötig) oder `Pruefprotokoll-Setup-<Version>.exe` installieren. Windows SmartScreen meldet beim ersten Start
„Unbekannter Herausgeber“ (die Datei ist nicht signiert): **Weitere Informationen › Trotzdem ausführen**.

Daten liegen unter `%APPDATA%\Pruefprotokoll\`:

| Datei / Ordner | Inhalt |
|---|---|
| `daten.json` | alle Kunden, Verteiler, Stromkreise, Messwerte – **gleiches Format wie am Mac** |
| `Bilder\` | Fotos und Bemerkungsbilder (gleiche Dateinamen wie am Mac) |
| `einstellungen.json` | Firma, Prüfer, Layout, Auswahllisten … |
| `Sicherungen\` | tägliche Kopie von `daten.json` (die letzten 30 Tage), Menü **Datei › Sicherungen öffnen** |

Mac → Windows: am Mac `~/Library/Application Support/Pruefprotokoll/daten.json` und den Ordner `Bilder` nach
`%APPDATA%\Pruefprotokoll\` kopieren (Menü **Datei › Datenordner öffnen**). Umgekehrt genauso.
Alternativ **Datei › Datenbank exportieren/importieren** (nur Daten, ohne Fotos) oder ETC-Dateien (.etc).

### Prüfgerät (PROFITEST M520R)
Der PROFITEST erscheint unter Windows als COM-Port (Treiber kommt mit Windows bzw. mit ETC).
Empfangen, Senden (immer mit vollständiger Sicherung vorher), Uhr, Licht, Display, Auswahllisten, Sequenzen – wie am Mac.
Ablage: `Dokumente\Prüfprotokoll\Transfer\Profitest_M\Receive|Send\Database`.

Zum **Senden** braucht die App eine von ETC erzeugte Sendedatei als Vorlage (CONFIG und Prüfsequenzen).
Sie sucht automatisch im ETC-Ordner (`…\Gossen-Metrawatt\Electric Testing Center\Transfer\Profitest_M\Send\Database`)
und in den eigenen Sendungen; sonst unter **Mehr › Einstellungen › Prüfgerät** eine `DB_….xml` wählen.
Der PE-Querschnitt wird nie ans Gerät gesendet.

### ETC-Software für die Messwerttabelle
Die Original-ETC-Messwerttabelle im Protokoll wird zur Laufzeit aus der Berichtsvorlage einer **installierten ETC-Software**
gelesen (`…\Electric Testing Center\Protocol\Reports\de\*.rdlc`) und nur lokal zwischengespeichert
(`etc-layout.json`). Sie ist absichtlich nicht Teil dieses Projekts. Die App sucht ETC automatisch unter
`C:\Program Files (x86)\Gossen-Metrawatt\`; sonst unter **Einstellungen › ETC-Software** den Ordner
„Electric Testing Center“ wählen. Ohne ETC wird das Verteiler-Protokoll ohne diese Tabelle erstellt.

## Selbst bauen

Voraussetzung: [Node.js 22](https://nodejs.org).

```
npm ci
npm start                 # App starten (zum Ausprobieren)
npm run dist              # portable .exe in dist\
npm run dist:installer    # Installationsprogramm (Setup.exe) in dist\
```

Die .exe lässt sich auch unter macOS/Linux bauen (`npm run dist`).

### Über GitHub (ohne eigenen Build-Rechner)
Unter **Actions › Windows-Build › Run workflow** wird die .exe gebaut (portable und Setup, mit Programmsymbol) und
erscheint unten bei „Artifacts“ zum Herunterladen. Ein Tag `v…` (z. B. `git tag v1.1.0 && git push --tags`) baut
zusätzlich ein Release mit beiden .exe-Dateien.

## Aufbau

| Datei | Entspricht am Mac |
|---|---|
| `src/shared/core.js` | Model, Catalog, Evaluation, Measurements, Checklisten, Verteiler-Prüfung (Logik) |
| `src/main/etcformat.js` | ETCFormat.swift (.etc lesen/schreiben, Gerätedaten) |
| `src/main/device.js` | DeviceLink, DeviceSync, SelectionLists |
| `src/main/pdf/*` | ETCReport, VPModern, VPReport (klassisch), Barcode |
| `src/main/etc.js`, `src/main/pdf/rdlc.js` | Fundorte der ETC-Installation, Layout aus der ETC-Vorlage lesen |
| `src/shared/report.js` | Report.swift (Kurzprotokoll) |
| `src/main/plan.js`, `src/renderer/plan.js` | PlanImport (Claude / Ollama) |
| `src/renderer/*` | Oberfläche (UI, StructureEditor, MeasureTable, DeviceView …) |

Unterschied zum Mac: Die Texterkennung ohne KI (Apple Vision) gibt es unter Windows nicht – Fotos/Schaltpläne werden mit
Claude oder lokal mit Ollama erkannt. Schriften: unter Windows die echten Calibri/Arial, sonst metrisch gleiche Ersatzschriften.
