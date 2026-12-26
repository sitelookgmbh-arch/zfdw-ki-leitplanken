Fixed
- **Einbau-Anleitung:** Die Befehlsblöcke in `README.md` und `hooks/README.md` enthalten keine
  Kommentare mehr. Interaktives zsh, die Standard-Shell auf macOS, liest `#` dort nicht als
  Kommentar: Beim Einfügen brach der Block ab, und keine Datei wurde angelegt. Die Hinweise stehen
  jetzt im Text davor. Im Abschnitt zum ersten Sprint wird auch `.claude/commands` angelegt.

Added
- **`hooks/tests/test-einbau.sh`:** führt die Befehlsblöcke beider Dateien in Wegwerf-Projekten aus,
  unter bash und im interaktiven zsh: leeres Projekt, vorhandene Dateien, Symlinks und zweiter Lauf,
  Rechte und Bytes genau. Sechs Gegenproben laufen mit.
