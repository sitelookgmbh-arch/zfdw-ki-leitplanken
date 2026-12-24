Added
- **Nachbesserungen je Änderung:** `werkzeuge/nachbesserungen.py --einzeln DATEI` schreibt eine
  CSV mit einer Zeile je PR auf der Hauptlinie: Übernahmezeit, Frist abgelaufen, Treffer nach
  Titel und nach Titel oder Branch, auslösende Korrektur-PRs, eigene Einordnung als Korrektur
  und geänderte Zeilen. Titel, Branch- und Personennamen stehen nicht darin. `--von` und
  `--bis` begrenzen den Nenner auf ein Zeitfenster der Übernahme, Korrekturen zählen weiter über
  die volle Liste. `--streng` bricht bei jedem Fehler von `git blame` ab. Ohne die neuen
  Optionen bleibt die Ausgabe gleich.
- Nebenbei nennt `hooks/README.md` für die Guard-Suite den aktuellen Stand von 156 Fällen (Linux).
