# Mitmachen

Danke, dass du helfen willst! Ein paar Hinweise:

## Fehler melden
Bitte über **Issues → Fehler melden**. Hilfreich sind: macOS-Version, Gerätemodell und Firmware des PROFITEST
(steht in der App unter „Gerät“), die Schritte bis zum Fehler und die Meldung der App.

**Bitte keine echten Kundendaten, Seriennummern oder Gerätedateien öffentlich anhängen.** Wenn eine Datei zum
Nachstellen nötig ist, entferne vorher Namen, Adressen und Seriennummern.

## Code beitragen
1. Fork anlegen, Branch erstellen.
2. Mit `./build.sh` bauen (nur Command Line Tools nötig, kein Xcode-Projekt).
3. Zum Testen eigene Daten verwenden: `PRUEF_DATA=/pfad/test.json build/Prüfprotokoll.app/Contents/MacOS/Pruefprotokoll`
4. Pull Request mit kurzer Beschreibung, was sich ändert und wie es getestet wurde.

Hinweise zum Code:
- SwiftUI, macOS 14+. Mit den Command Line Tools fehlt das Makro-Plugin: statt `@State`/`@Observable` bitte
  `ObservableObject` + `@StateObject`/`@Published` verwenden.
- Oberfläche und Kommentare auf Deutsch.

## Was nicht ins Projekt gehört
- Code, Vorlagen, Grafiken, Logos oder Texte aus fremder, proprietärer Software.
- Funktionen, die das Prüfgerät gefährden (Firmware-Update, Reset, Ändern von Kalibrier- oder Seriennummern).

Mit einem Beitrag stimmst du zu, dass er unter der GPL-3.0 veröffentlicht wird.
