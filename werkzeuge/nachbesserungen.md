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
    [--branch-praefix fix/] [--von ZEIT] [--bis ZEIT] [--einzeln DATEI] [--streng]
```

Mit festem `--stand` ergibt ein zweiter Lauf dieselbe Ausgabe. Das Skript **bricht ab**
(Exit 3), statt eine zu kleine Zahl zu liefern: bei einem flachen Klon, bei einer PR-Liste, die
`--limit` erreicht, und bei einem erkannten Rebase-Merge. Die Erkennung des Rebase-Merges ist
eine Heuristik (Commit ohne PR direkt davor, gleicher Committer, gleiche Zeit).

- **Zeitfenster `--von`, `--bis`** (UTC, je einschließlich; `JJJJ-MM-TT` oder
  `JJJJ-MM-TTTHH:MM:SSZ`, ein Datum bei `--bis` meint das Ende des Tages): begrenzt nur den
  Nenner auf PRs, die im Fenster übernommen wurden. Zuordnung und Korrekturen laufen über die
  volle PR-Liste. Eine Korrektur nach `--bis` zählt also für eine Änderung davor. Die Ausgabe
  nennt das Fenster in einer zusätzlichen Zeile.
- **Einzelausgabe `--einzeln DATEI`:** CSV mit einer Zeile je PR auf der Hauptlinie (mit
  Fenster: je PR im Fenster), nach Nummer sortiert. Spalten: `pr`, `uebernahme_utc`,
  `frist_abgelaufen`, `treffer_titel`, `treffer_titel_oder_branch`, `ausloesende_korrekturen`
  (Nummern, durch Leerzeichen getrennt), `korrektur_nach_titel`, `korrektur_nach_branch`,
  `geaenderte_zeilen` (hinzugefügt plus gelöscht gegenüber dem ersten Elternteil, Binärdateien
  zählen 0). Titel, Branch- und Personennamen stehen nicht darin. Die Zeilen mit
  `frist_abgelaufen = ja` ergeben den Nenner, darunter die mit `ja` in den beiden
  Treffer-Spalten die zwei Zählzeilen. Geschrieben wird nur nach einer vollständigen Messung.
- **`--streng`:** bricht bei jedem Fehler von `git blame` ab (Exit 3), statt die Datei
  auszulassen und einen Hinweis auszugeben. Ohne die Option bleibt es beim Hinweis.

Ohne die neuen Optionen ist die Ausgabe dieselbe wie vorher.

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
Zuordnung, Frist, Nenner, Rebase-Erkennung, Zeitfenster, `--streng` und die Treffer-Spalte der
CSV.
