# Vorlagen

Zum Kopieren ins eigene Projekt. Platzhalter in `{{DOPPELTEN_KLAMMERN}}` ersetzen.

| Vorlage | Ziel im Projekt | Zweck |
|---|---|---|
| [`PLAN.md`](PLAN.md) | `docs/plan/PLAN.md` | Das Vorhaben: Ziel, Sprint-Liste, Reihenfolge, Annahmen |
| [`sprint-NN.md`](sprint-NN.md) | `docs/plan/sprint-NN-<slug>.md` | Ein Arbeitsabschnitt: Write-Scope, Akzeptanzkriterien, Abweichungen mit Risikoabnahme, Nachweise, Ergebnis |
| [`AGENTS.md`](AGENTS.md) | `AGENTS.md` (Repo-Wurzel) | Anweisungsdatei, herstellerneutral, schlank gehalten — Richtwert 200 Zeilen |
| [`CLAUDE.md`](CLAUDE.md) | `CLAUDE.md` (neben `AGENTS.md`) | Brücke für Claude Code: importiert `AGENTS.md`, dazu nur, was allein für Claude Code gilt |
| [`entscheidung.md`](entscheidung.md) | `docs/decisions/JJJJ-MM-TT-<slug>.md` | Eine Entscheidung in fünf Pflichtfeldern, dazu „Fakt oder Urteil?“ vor der Gegenprüfung und Implementierungsnotizen nach der Umsetzung |

## `docs/plan/` neben `docs/decisions/`

Zwei Ordner, zwei Zeitachsen:

- **`docs/decisions/`** — warum etwas so entschieden wurde. Dauerhaft, wird selten geändert.
- **`docs/plan/`** — was als Nächstes passiert und wer welche Datei anfasst. Arbeitsbegleitend,
  ändert sich täglich, bleibt danach als Begründungsspur zum Diff liegen.

Ein leerer `docs/plan/` ist kein Mangel. Ein Vorhaben ohne Plan schon.

## Lebenszyklus einer Sprint-Datei

`geplant` → `laufend` → `pruefung` → `abgeschlossen`
(oder `blockiert` — mit einer Zeile, **worauf** gewartet wird).

Beim Abschluss: `## Ergebnis` füllen, Changelog-Notiz nach dem Verfahren des Projekts übertragen
(`CHANGELOG.md` oder Fragment), **dann erst** `status: abgeschlossen`.
