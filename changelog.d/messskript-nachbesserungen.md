Added
- **Messskript `werkzeuge/nachbesserungen.py`:** zählt, wie viele gemergte Pull Requests
  innerhalb einer Frist (Standard 30 Tage) nachgebessert wurden: Ein später gemergter
  Korrektur-PR ändert oder löscht eine Zeile, die `git blame` dem früheren PR zuschreibt.
  Hauptmaß ist die Erkennung der Korrektur am Titel, eine zweite Zeile nimmt den Branch `fix/`
  hinzu. Frist und Titel-Wörter sind per Option änderbar. Es zählen nur PRs, deren Frist am
  Stand abgelaufen ist. Bei Merge-Commits gehören die Commits des Branches zum PR. Bei flachem
  Klon, abgeschnittener PR-Liste oder erkanntem Rebase-Merge bricht das Skript ab, statt eine zu
  kleine Zahl zu liefern. Nur Standardbibliothek, dazu git und gh; das Skript liest nur.
  Beschreibung und Grenzen in `werkzeuge/nachbesserungen.md`. Tests mit im Test erzeugten
  Repos laufen ohne Netz im neuen CI-Job, mit Rot-Beweis für Zuordnung, Frist, Nenner und
  Rebase-Erkennung.
