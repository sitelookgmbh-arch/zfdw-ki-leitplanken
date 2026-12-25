Added
- **Nachbesserungen je Änderung:** `werkzeuge/nachbesserungen.py --einzeln DATEI` schreibt eine
  CSV mit einer Zeile je PR auf der Hauptlinie: Übernahmezeit, Frist abgelaufen, Treffer nach
  Titel und nach Titel oder Branch, auslösende Korrektur-PRs, eigene Einordnung als Korrektur
  und geänderte Zeilen. Titel, Branch- und Personennamen stehen nicht darin. `--von` und
  `--bis` begrenzen den Nenner auf ein Zeitfenster der Übernahme, Korrekturen zählen weiter über
  die volle Liste. `--streng` bricht bei jedem Fehler von `git blame` ab. Ohne die neuen
  Optionen bleibt die Messausgabe gleich; Hilfe und Aufruffehler von `argparse` ändern sich.
  Die CSV wird über eine temporäre Datei geschrieben: Scheitert das, bleibt eine vorhandene
  Datei unverändert, Exit 3 ohne Traceback. Eine vorhandene CSV behält ihre Rechte, ein
  symbolischer Link bleibt.
- **Nachbesserungen, Diff-Auswertung:** Das Skript setzt die Diff-Optionen fest, sodass
  `diff.noprefix`, ein externes Diff-Programm, Textkonvertierung, `diff.interHunkContext`,
  `diff.algorithm`, `diff.renameLimit`, `diff.ignoreSubmodules`, `core.bigFileThreshold`,
  `core.attributesFile` und `GIT_DIFF_OPTS` nicht wirken. `git blame` läuft ohne
  Textkonvertierung und ohne `blame.ignoreRevsFile`. Aktive Zeilen in `.git/info/attributes`
  brechen ab. Versionierte `.gitattributes` wirken weiter. Eine gelöschte Zeile `-- alt` gilt nicht mehr als Dateikopf, Pfade
  in Anführungszeichen werden aufgelöst, Zeilen nur an `\n` getrennt. Vorher fielen Korrekturen
  in diesen Fällen still aus der Zählung, jetzt zählen sie. Was das Skript nicht versteht, bricht
  mit Exit 3 ab.
- Nebenbei nennt `hooks/README.md` für die Guard-Suite den aktuellen Stand von 156 Fällen (Linux).
