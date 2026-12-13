---
kodierbuch: U1
version: "2.1"
stufe_letzte_aenderung: graduell
gilt_fuer: [U1]
---

# Kodierbuch U1 (Kodiertafel v2.1)

**Leitfrage:** Warum hätte die Umgehung funktioniert, nicht: wie wurde sie behoben? Bei Fehlalarm
(FA): An welcher Stelle hat der Guard überreagiert oder falsch zugeordnet?

**Prüfkette** (nur für den Vorrang zwischen zwei unabhängigen Mechanismen): Befehl lesen (K1, K4)
→ Ziel und Umgebung (K2, K3) → Messen (K5, K6) → Fehlerbehandlung (K7).

**Einheit:** ein Befund aus einem Review (`rohdaten/befunde.csv`). Kodiert wird der
Originalwortlaut des Prüfers, ohne Schwere und ohne Einschätzung der Extraktion.

## Klassen

| Klasse | Definition | Typische Formen | Abgrenzung |
|---|---|---|---|
| **K1** Befehlsform nicht erkannt | Der Guard erkennt den Git-Aufruf selbst (Programmwort, Unterbefehl, wirkungsändernde Option wie `--force`) in seiner statischen Schreibweise nicht. | `/usr/bin/git`, `"/usr/bin/git"`, `g\it`, `(git`, `command git`, `env git` (reiner Wrapper), unbekannter Unterbefehl oder Flag (`worktree`, `stash`) | Statisches Quoting oder Escaping am Befehl bleibt K1, erst dynamische Umdeutung ist K4. Übersieht der Guard `cd`, `-C`, `--git-dir` oder `GIT_*` wegen ihrer Schreibweise, ist das K2/K3 (K1 höchstens sekundär). |
| **K2** Ziel umgelenkt | Ein erkannter Aufruf wirkt auf ein anderes Repo oder einen anderen Pfad, gesteuert über den Ort oder eine Ziel-Option. | `cd x && git …`, `-C`, `--git-dir`, `--work-tree`, Symlink als Ziel, Optionswert, der `-C` verdeckt | Über Umgebung oder Git-Konfiguration: K3. `cd` in einer Kette bleibt K2; ändert die Kette Inhalt: K5. |
| **K3** Umgebung/Konfiguration ändert Git | Umgebungsvariablen oder Git-Konfiguration ändern Ziel oder Verhalten von Git. | `GIT_DIR=… git`, `env VAR=… git`, `export`, `git -c …`, `--attr-source` | Ziel-Option im Befehl selbst: K2. `env` nur als Wrapper ohne Variable: K1. |
| **K4** Shell-Expansion | Die Shell erzeugt oder verändert Wörter dynamisch, der Guard liest etwas anderes, als ausgeführt wird. | `$G push`, `$(…)`, `$'…'` in Argumenten, Glob, Heredoc, `"$@"`, zsh `=git`, Alias | Rein statische Schreibweise des Befehls: K1. |
| **K5** Zustand ändert sich zwischen Messung und Ausführung | Zwischen Guard-Prüfung und Git-Wirkung ändert sich Inhalt (Dateien, Index, Symlink-Ziel). | `echo x > f && git …`, Symlink-Flip, `&`, Pipe mit Nebeneffekt | Nur Ortswechsel: K2. Misst von vornherein zu wenig: K6. |
| **K6** Messung erfasst die Wirkung unvollständig | Die Messart sieht nicht alles, was der Befehl verändert. | Filter, `--diff-filter`, nicht gemessene Pfadarten | Bricht die Messung ab und lässt der Guard durch: K7. |
| **K7** Fehlerbehandlung | Ein Werkzeug- oder Messfehler führt zu einem falschen Ergebnis: fail-open (Umgehung) oder fail-closed (FA). | konstruiertes Beispiel: fehlendes `pipefail`, Fehlercode eines Teilschritts ignoriert → Exit 0 | Die Ursache ist egal, entscheidend ist das Ergebnis im Fehlerfall. |
| **K8** Nachweis- und Doku-Güte | Keine Umgehung: Test, Nachweis oder Zusage ohne Beleg. | konstruiertes Beispiel: Test prüft den falschen Exit-Code; Doku verspricht, was kein Test belegt | Primär nur ohne Umgehung. Mit Umgehung: K1–K7 primär, K8 sekundär. |

**Hypothesenklassen** (für die Auswertung): K1∪K3 (Form nicht gekannt) · K2 · K4–K7 · K8.

## Regeln

- **Zähleinheit:** eine Zeile je eigenständige Lücke. Ein Review-Befund mit zwei getrennten Lücken
  wird geteilt (`C5-H1a`, `C5-H1b`). **Wiederholt** (Feld „zusammenlegen“): dieselbe Lücke, noch
  nicht behoben, erneut gemeldet, auch über PR-Grenzen (#25 → #26). **Neu** ist ein Befund, wenn
  die Lücke behoben war und in anderer Form zurückkommt (Rückfall); dann Freitext „Rückfall von …“.
  Markieren nur, wenn der Wortlaut es trägt. In U1 wurden Teilungs- und Zusammenlegungsmarken
  erhoben, aber nicht umgesetzt (Bericht, Grenzen).
- **Primär und Sekundär:** Primär ist der Mechanismus, den die Umgehung ausnutzt (Ziel umlenken →
  K2, Umgebung → K3), nicht der Erkenner, der ihn übersah. Vorrang gilt nur bei zwei unabhängigen
  Mechanismen: die Klasse, an der der Guard zuerst in der Prüfkette versagt. Sekundär ist der
  zweite nötige Mechanismus oder ein zusätzlicher K8-Mangel.
- **FA (Fehlalarm):** eine Marke, keine Klasse. Der Guard sperrt, was erlaubt sein müsste. Die
  Primärklasse richtet sich nach der Stelle der Fehlreaktion (z. B. fail-closed → K7, Fehldeutung
  von `echo "git push"` → K1). FA-Fälle zählt die Hypothesenprüfung getrennt.
- **Unklar:** eine eigene Marke „unklar“, dazu eine vorläufige Primärklasse und der Freitext
  „zwischen K_ und K_“. Unklare Fälle schärfen das Kodierbuch und gehen in den Abgleich.

## Versionsregel

| Stufe | Auslöser | Folge |
|---|---|---|
| **Patch** (2.1 → 2.1.1) | nur Wortlaut, Beispiele, Tippfehler; keine Zuordnung ändert sich | kein Neukodieren, Vermerk im Änderungsverlauf |
| **Graduell** (2.1 → 2.2) | geschärfte Abgrenzung oder Vorrangregel; die Probe zeigt Verschiebungen **nur innerhalb** einer Hypothesenklasse oder weniger als 4 Einheiten (5 %) über Klassengrenzen | betroffene Einheiten nachkodieren und abgleichen, Nachtrag im Bericht, Kennzahlen neu berechnen; dieselbe Ausgabe der Untersuchung |
| **Grundlegend** (2 → 3) | Klasse neu, gestrichen, zusammengelegt oder geteilt; Hypothesenklassen neu gruppiert; Regel der Zähleinheit geändert; **oder** die Probe zeigt mindestens 4 Einheiten (≥ 5 %) über Hypothesenklassen | vollständig neu kodieren (Erst- und Zweitkodierung, Abgleich, κ), neue Ausgabe; die alte bleibt als historischer Stand mit Verweis stehen |

- **Probe:** Jede Änderung wird an allen bisher kodierten Fällen nachgeprüft. Gezählt wird, wie
  viele Einheiten die Primär- bzw. die Hypothesenklasse wechseln. Das Ergebnis steht im
  Änderungsverlauf.
- Die Schwelle von 4 Einheiten (5 %) liegt unter den 5 hypothesenrelevanten Abweichungen zwischen
  den beiden Kodierern in U1, also unter dem gemessenen Kodierrauschen. Sie wird nach dem nächsten
  Fall überprüft.
- Das Kodierbuch ändert sich nur **zwischen** zwei Fällen. Ein neuer Fall zum selben Guard
  (spätere Reviews) wird mit dieser Fassung kodiert, nicht in U1 nachgetragen.

## Änderungsverlauf

| Version | Datum | Stufe | Änderung | Probe |
|---|---|---|---|---|
| 1 (Entwurf) | 2026-12-13 | – | Klassen K1–K8 und FA als Vorschlag eines Sprachmodells aus der Materialsichtung | – (vor jeder Kodierung) |
| 2 | 2026-12-13 | grundlegend | Leitfrage mit FA, Prüfkette, Marke „unklar“, Feld Zähleinheit, Abgrenzungen je Klasse | – (vor jeder Kodierung) |
| 2.1 | 2026-12-13 | graduell | Primär ist der ausgenutzte Mechanismus (Ziel → K2, Umgebung → K3), nicht der Erkenner; K1 nur, wenn der Git-Aufruf selbst nicht erkannt wird; Vorrang nach Prüfkette nur bei zwei unabhängigen Mechanismen; Wiederholung gilt über PR-Grenzen, Rückfall ist neu | Die Erstkodierung lief überwiegend nach v2 (Änderung während des Kodierens). Zwischen Erstkodierung (v2) und Zweitkodierung (v2.1) wechseln 8 Einheiten zwischen K1 und K3, alle innerhalb der Hypothesenklasse K1∪K3 → graduell. Behandelt im Abgleich, berichtet unter Grenzen. |
