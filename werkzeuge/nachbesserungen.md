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
  Treffer-Spalten die zwei Zählzeilen. Geschrieben wird nur nach einer vollständigen Messung,
  erst in eine temporäre Datei im Zielordner, dann ersetzt. Scheitert das Schreiben, bleibt eine
  vorhandene CSV unverändert, und das Skript endet mit Exit 3 und einer Zeile Meldung. Eine
  vorhandene CSV behält ihre Zugriffsrechte, eine neue richtet sich nach der umask. Ist das Ziel
  ein symbolischer Link, wird die Datei ersetzt, auf die er zeigt; der Link bleibt.
- **`--streng`:** bricht bei jedem Fehler von `git blame` ab (Exit 3), statt die Datei
  auszulassen und einen Hinweis auszugeben. Ohne die Option bleibt es beim Hinweis.

Ohne die neuen Optionen ist die **Messausgabe** dieselbe wie vorher: Zählzeilen, Hinweise und
Abbruchmeldungen der Messung. Nicht gleich bleiben die Hilfe und die Meldungen zu Aufruffehlern,
die `argparse` erzeugt. Abkürzungen wie `--st` sind jetzt mehrdeutig (`--stand`, `--streng`).

## Diff-Auswertung

Das Skript setzt bei jedem Diff-Aufruf diese Optionen fest, sodass die genannten Nutzer- und
Repo-Einstellungen nicht wirken:

- Präfixe `a/` und `b/` (`diff.noprefix`, `diff.mnemonicPrefix`, `diff.srcPrefix`)
- kein externes Diff-Programm, keine Textkonvertierung
- keine zusammengelegten Blöcke (`diff.interHunkContext`), Pfade ab der Wurzel (`diff.relative`)
- Verfahren Myers wie Gits Vorgabe (`diff.algorithm`)
- Umbenennungen ohne Grenze (`diff.renameLimit`). Bei sehr vielen Umbenennungen kann das dauern,
  zählt aber nicht still anders.
- Submodule im Standardformat und immer berücksichtigt (`diff.submodule`, `diff.ignoreSubmodules`)
- Binärgrenze auf Gits Vorgabe von 512 MiB (`core.bigFileThreshold`), keine nutzerweiten Attribute
  (`core.attributesFile`); `GIT_DIFF_OPTS` wird nicht weitergegeben

`git blame` läuft ohne Textkonvertierung und ohne `blame.ignoreRevsFile`. Aktive Zeilen in
`.git/info/attributes` lassen sich per Aufruf nicht abschalten: Dann bricht das Skript ab (Exit 3).
Andere Einstellungen sind nicht festgelegt.

Kopf und Inhalt trennt es über die Blocklängen der `@@`-Zeile. Eine gelöschte Zeile `-- alt`
steht im Diff als `--- alt` und ist Inhalt, kein Dateikopf. Pfade in Anführungszeichen (Tabulator,
Anführungszeichen, Steuerzeichen) löst es auf. Zeilen trennt es nur an `\n`, nicht an U+2028,
Seitenvorschub oder Wagenrücklauf. Was nicht in dieses Schema passt, bricht mit Exit 3 ab
(„Diff nicht lesbar“), statt eine Datei still auszulassen.

## Grenzen

- **Eine Nachbesserung ist kein Fehler.** Gezählt wird, dass Code eines PR binnen der Frist
  per Korrektur geändert wurde, nicht warum. Auch eine Anpassung an neue Anforderungen kann
  `fix` heißen.
- **Korrekturen vor dem Merge fehlen.** Was im Review oder auf dem Branch korrigiert wurde,
  sieht die Zählung nicht.
- **Reine Ergänzungen fehlen.** Fügt B nur Zeilen hinzu, gibt es nichts zu blamen.
- **Versionierte Attribute und Git-Versionen.** Eine im Repo versionierte `.gitattributes` wirkt
  weiter (etwa `-diff`, das eine Datei als binär behandelt). Verschiedene Git-Versionen können
  verschieden zählen. Zum Vergleich zweier Läufe die Git-Version mit festhalten.
- **Abbruch von außen.** Wird das Skript während des Schreibens beendet (etwa SIGTERM), kann eine
  temporäre Datei `.einzeln-*.tmp` im Zielordner liegen bleiben. Die vorhandene CSV bleibt.
- **Git-Meldungen gehen unverändert durch.** Bricht ein Git-Aufruf ab, nennt die Meldung den
  Fehlertext von Git, und der kann Pfade oder Namen enthalten. Das Werkzeug läuft lokal. Wer
  eine Abbruchmeldung weitergibt, liest sie vorher.
- **Kein Vergleich.** Die Zahl hängt an Titelgewohnheiten, Merge-Art, PR-Größe und Zeitraum
  des Repos. Zahlen zweier Repos oder Teams sind damit nicht vergleichbar, auch nicht mit
  Studien, die je Zeile statt je PR zählen.

Tests ohne Netz: `python3 werkzeuge/tests/test_nachbesserungen.py`, mit Rot-Beweis für
Zuordnung, Frist, Nenner, Rebase-Erkennung, Zeitfenster, `--streng`, die Treffer-Spalte der
CSV, mehrere Auslöser, das Schreiben der CSV und die Diff-Auswertung (Dateikopf, Zeilentrennung,
Präfixe, fehlender Zeilenumbruch am Dateiende).
