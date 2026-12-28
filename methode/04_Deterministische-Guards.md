# 04 — Deterministische Guards statt advisory Regeln

> **Kurz:** Eine Anweisungsdatei ist ein Vorschlag an ein Sprachmodell. Wo eine Grenze **nie** fallen
> darf, gehört sie in Code, der nicht abwägt.

## Das Problem

Ein Assistent, der eine Regel in 99 von 100 Fällen befolgt, ist beeindruckend — und für
personenbezogene Daten, Secrets oder ein Produktivsystem trotzdem unbrauchbar. Der hundertste Fall
ist der, der zählt.

Dazu kommt: Der Regelbruch sieht selten aus wie ein Regelbruch. Er sieht aus wie ein hilfreicher
Zwischenschritt.

Das klassische Beispiel ist nicht `git add kundendaten.json` — davor warnt jede Anweisungsdatei
erfolgreich. Es ist `git add -A` nach einem Arbeitsschritt, bei dem die Datei nicht im `.gitignore`
stand. **Der Dateiname taucht im Befehl gar nicht auf.** Eine textuelle Regel, die auf den Dateinamen
zielt, greift hier prinzipiell nicht — sie hat nichts zu prüfen.

## Die Regel

Für jede Grenze zwei Fragen:

1. **Was passiert im schlimmsten Fall, wenn sie einmal fällt?** Ärger, Nacharbeit, Peinlichkeit →
   advisory reicht. Meldepflicht, Vertragsbruch, Datenabfluss, kaputtes Produktivsystem → Hook.
2. **Kann man den Verstoß maschinell erkennen, bevor er wirkt?** Wenn ja, gehört er in einen
   `PreToolUse`-Hook. Wenn nein, gehört er in einen menschlichen Freigabeschritt — nicht in eine
   Bitte an das Modell.

Ein Hook ist eine schlichte Sache: ein Skript, das vor dem Werkzeugaufruf läuft, den Befehl ansieht
und ihn ablehnt. Kein Modell, keine Abwägung, kein Kontext, der ihn verdrängen könnte.

## Was einen Guard brauchbar macht

**Auf die Wirkung prüfen, nicht auf die Formulierung.** Nicht „steht der verbotene Dateiname im
Befehl?", sondern „welche Dateien würde dieser Befehl der Versionsverwaltung hinzufügen?". Der
Unterschied ist der ganze Punkt — siehe `git add -A` oben.

**Und die Wirkung messen, nicht schätzen.** Es gibt fast immer einen Weg, das Werkzeug selbst zu
fragen, statt aus dem Zustand daneben zu schließen: `git add --dry-run` sagt, was gestagt würde,
`nginx -t` sagt, ob die Konfiguration trägt, ein Paketmanager hat einen Trockenlauf. Wer stattdessen
`git status` liest, misst etwas Ähnliches — und liegt genau dann falsch, wenn es darauf ankommt.

**Ein Guard ohne Voraussetzung darf nicht still durchlassen.** Fehlt ihm ein Werkzeug, eine Datei
oder eine Variable, ist sein Ergebnis „unbekannt", nicht „unbedenklich" — und in einem Guard heißt
unbekannt: blocken und sagen, was fehlt. Das ist dieselbe Regel wie beim Prüfskript in
[05](05_Verifikation-statt-Behauptung.md), nur mit umgekehrtem Vorzeichen: Ein Prüfskript ohne
Voraussetzung darf nicht Grün melden, ein Guard ohne Voraussetzung nicht Durchfahrt. Ein Schutz, der
auf einem frisch aufgesetzten Rechner unbemerkt abgeschaltet ist, ist gefährlicher als gar keiner,
weil niemand ihn vermisst.

**Fehlalarme kosten mehr als sie scheinen.** Ein Guard, der zu oft grundlos blockt, wird erfahrungsgemäß umgangen — und danach schützt er nicht mehr.
Zur Testsuite gehören deshalb ausdrücklich die Fälle, die
**nicht** greifen dürfen.

**Der Guard braucht Tests.** Er ist die Komponente, die im Ernstfall als einzige zwischen Fehler und
Schaden steht, und er wird nie im Alltag ausgelöst — also merkt niemand, wenn er kaputtgeht. Nach
jeder Änderung am Guard oder an den Vorlagen die Suite laufen lassen. Sie prüft die Guard-Logik und
die mitgelieferten Muster, nicht die eigenen Muster eines Projekts: Für ein eigenes Muster eine
Probedatei anlegen, `git add` am Guard prüfen und die Pfadregel in `.gitleaks.toml` nachziehen —
siehe [hooks/README.md](../hooks/README.md#warum-es-tests-gibt).

**Grün beweist erst etwas, wenn Rot möglich ist.** Eine Testsuite, die nur gegen den heilen Guard
läuft, zeigt nicht, dass sie einen kaputten bemerken würde. Den Nachweis liefert ein Rot-Beweis:
absichtlich beschädigte Fassungen des Guards, gegen die die Suite rot werden muss — siehe
[05 — Rot-Beweis](05_Verifikation-statt-Behauptung.md#rot-beweis--kann-die-prüfung-überhaupt-fehlschlagen)
und `hooks/tests/rot-beweis.sh`.

**Der Guard ersetzt die Regel nicht, er ergänzt sie.** In der Anweisungsdatei steht weiterhin, was
gilt und warum — sonst arbeitet der Assistent gegen eine Wand, deren Grund er nicht kennt, und sucht
Umwege.

## Grenzen

**Ein Guard sieht nur die Aufrufe, an denen er hängt.** Ein `PreToolUse`-Hook prüft, was der
Assistent über sein Werkzeug ausführt. Ein Mensch im Terminal, ein anderes Werkzeug oder ein
Skript, das selbst `git` aufruft, laufen an ihm vorbei. Und ein Guard auf `git add` prüft das
Hinzufügen, nicht das Hinausgehen: `git push` bereits verfolgter Dateien, Kopieren, Hochladen oder
ein Netzwerkaufruf sind andere Wege. Daraus folgt eine Staffel statt eines Schutzes: Werkzeug-Hook
vor dem Befehl, git pre-commit-Hook vor dem Commit (greift bei `git commit` und, mit pre-merge-commit, bei
automatischen Merges, nicht bei Cherry-Pick oder Rebase ohne Konflikt oder `git commit-tree`; mit `--no-verify`
umgehbar), serverseitige Prüfung vor dem entfernten Repo (Secret-Scanner in CI, Branch-Schutz).
Wer mit einem Guard wirbt, nennt, welche Stufe er abdeckt.

| Schicht | Fängt | Fängt nicht | Umgehung | Gegenmittel |
|---|---|---|---|---|
| **1 Werkzeug-Guard** | `git add`/`git commit` des Assistenten, die eine geschützte Datei erfassen würden | Befehle außerhalb des Assistenten-Werkzeugs; geschützte Dateien, die schon unverändert im Index liegen (bei jedem Befehl: `git commit` mit oder ohne `-a` und Pfade, erneutes `git add`); Geheimnisse in harmlos benannten Dateien | Terminal, Skript | Schicht 2 |
| **2 pre-commit** (Guard `--staged` + Secret-Scanner; dazu pre-merge-commit) | `git commit` und automatische Merges (getestet): geschützte Pfade und Inhaltsmuster | Commits ohne installierte Hooks; Cherry-Pick und Rebase ohne Konflikt sowie `git commit-tree` (lösen weder pre-commit noch pre-merge-commit aus); Inhalte ohne bekanntes Muster | `--no-verify` | Schicht 3 |
| **3 Server** (Scanner als Pflicht-Check, Push Protection, Branch-Schutz) | Commits vor dem Merge samt Merge-Diffs, egal mit welchem Werkzeug entstanden | was nie gepusht wird; der CI-Check blockt den Merge, nicht den Push | Push Protection mit Begründung (Audit-Log); Admins am Branch-Schutz vorbei, solange nicht eingeschlossen | Geheimnis widerrufen; Audit-Log; Admins einschließen |

Die Vorlagen dazu, die Belege je Zelle und die Quellen stehen in
[hooks/README.md — Drei Schichten](../hooks/README.md#drei-schichten).

**Präzise messen, aber nie auf Kosten des Schutzes.** Ein Guard, der `git add notiz.md` blockt, weil
daneben eine unverfolgte `.env` liegt, misst den falschen Befehl. Gezielt messen darf er nur, was er
sicher lesen kann; alles andere (Ketten, `$(…)`, Variablen, Platzhalter) misst er so breit wie
vorher. Wer Fehlalarme abbaut, beweist mit dem Rot-Beweis, dass der Schutz geblieben ist.

Ein Guard prüft, was ein Werkzeugaufruf tut. Er prüft nicht, was jemand meint. Gegen eine falsche
fachliche Entscheidung, ein schlechtes Datenmodell oder eine unklare Anforderung hilft kein Hook —
dafür gibt es das Mensch-Gate aus [01 — Sprintplan](01_Sprintplan-und-Write-Scope.md#6-ein-gate-das-kein-agent-aufmacht).

## Prüfen

- [ ] Gibt es eine Regel mit Rechts- oder Datenschutzfolge, die nur als Text existiert?
- [ ] Prüft der Guard die Wirkung des Befehls — oder nur dessen Wortlaut?
- [ ] Existiert eine Testsuite, und enthält sie bewusste Nicht-Treffer?
- [ ] Wird die Suite rot, wenn man den Guard absichtlich beschädigt (`rot-beweis.sh`)?
- [ ] Misst der Guard die Wirkung — oder liest er einen Zustand daneben und schließt daraus?
- [ ] Was tut er, wenn eine seiner Voraussetzungen fehlt? Blocken ist die einzige richtige Antwort.
- [ ] Ist dokumentiert, welche Wege er nicht sieht — und welche Stufe sie stattdessen abdeckt?
- [ ] Weiß der Assistent aus der Anweisungsdatei, warum er blockiert wird?
