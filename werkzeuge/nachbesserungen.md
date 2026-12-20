# Nachbesserungen zählen

`nachbesserungen.py` zählt, wie viele gemergte Pull Requests innerhalb einer Frist nachgebessert
wurden. Das Skript liest nur: git und `gh pr list`, keine Schreibzugriffe.

## Was gezählt wird

Ein Pull Request A gilt als nachgebessert, wenn ein später gemergter **Korrektur-PR** B
innerhalb der Frist (Standard 30 Tage) mindestens eine Zeile ändert oder löscht, die
`git blame` am Stand vor B einem Commit von A zuschreibt.

- **Korrektur-PR, Hauptmaß:** Der Titel beginnt mit `fix`, `behebe`, `korrigiere`, `repariere`
  oder `revert`, oder er enthält `revert`. Beide Listen sind per Option änderbar.
- **Zweite Zeile:** zusätzlich PRs, deren Branch mit `fix/` beginnt.
- **Nenner:** nur PRs, deren Frist am gewählten Stand abgelaufen ist. Jüngere fehlen, sonst
  sähe die Zahl kleiner aus, als sie ist.
- **Commits von A:** bei Squash-Merge der eine Commit, bei Merge-Commit auch die Commits des
  Branches.

## Aufruf

```bash
python3 werkzeuge/nachbesserungen.py --repo <klon> --stand <commit> [--frist 30]
    [--titel-woerter fix,behebe,korrigiere,repariere,revert] [--titel-enthaelt revert]
    [--branch-praefix fix/]
```

Mit festem `--stand` ergibt ein zweiter Lauf dieselbe Ausgabe. Das Skript **bricht ab**
(Exit 3), statt eine zu kleine Zahl zu liefern: bei einem flachen Klon, bei einer PR-Liste, die
`--limit` erreicht, und bei einem erkannten Rebase-Merge. Die Erkennung des Rebase-Merges ist
eine Heuristik (Commit ohne PR direkt davor, gleicher Committer, gleiche Zeit).

## Grenzen

- **Eine Nachbesserung ist kein Fehler.** Gezählt wird, dass Code eines PR binnen der Frist
  per Korrektur geändert wurde, nicht warum. Auch eine Anpassung an neue Anforderungen kann
  `fix` heißen.
- **Korrekturen vor dem Merge fehlen.** Was im Review oder auf dem Branch korrigiert wurde,
  sieht die Zählung nicht.
- **Reine Ergänzungen fehlen.** Fügt B nur Zeilen hinzu, gibt es nichts zu blamen.
- **Kein Vergleich.** Die Zahl hängt an Titelgewohnheiten, Merge-Art, PR-Größe und Zeitraum
  des Repos. Zahlen zweier Repos oder Teams sind damit nicht vergleichbar, auch nicht mit
  Studien, die je Zeile statt je PR zählen.

Tests ohne Netz: `python3 werkzeuge/tests/test_nachbesserungen.py`, mit Rot-Beweis für
Zuordnung, Frist, Nenner und Rebase-Erkennung.
