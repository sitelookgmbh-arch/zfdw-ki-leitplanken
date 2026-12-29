# zfdw-ki-leitplanken

**Eine Arbeitsweise für Projekte, in denen ein KI-Assistent mitbaut.** Kein Framework, keine
Installation — dreizehn Methoden-Dokumente, fünf Vorlagen, vier Slash-Commands, zwei Hooks für den
Assistenten, zwei git-Hooks, ein Prüfskript und ein Sammelskript für Changelog-Fragmente, die man
einzeln übernehmen kann. Voraussetzungen je Schicht: Methoden und Vorlagen brauchen nichts. Der
Guard braucht `bash`, `git` und **`jq`**; fehlt `jq`, blockt er (fail-closed) — siehe
[hooks/README.md](hooks/README.md#grenzen). Der pre-commit-Hook braucht zusätzlich gitleaks, die
CI-Prüfung zusätzlich Python ab 3.11.

| | |
|---|---|
| **Version** | v0.3.0 |
| **Werkzeug** | geschrieben für [Claude Code](https://claude.com/claude-code); der Guard läuft unverändert auch unter Codex und als git pre-commit-Hook für jeden anderen Assistenten — siehe [Mit anderen Assistenten](#mit-anderen-assistenten) |
| **Sprache** | Deutsch |
| **Lizenz** | [Apache-2.0](LICENSE) — frei nutzbar, auch kommerziell |
| **Herausgeber** | **Wirkarchitektur** · sitelook GmbH, Neuss — [wirkarchitektur.de](https://wirkarchitektur.de) |

---

## Wofür das gut ist

Ein KI-Assistent, der Code schreibt, ist nach zwei Wochen produktiver Nutzung an denselben vier
Stellen unzuverlässig:

1. **Er vergisst das Vorhaben.** Was im Chat-Verlauf steht, ist nach einem Kontext-Reset weg.
2. **Er baut mehr, als vereinbart war.** Aus „Login reparieren" wird ein Umbau der Navigation.
3. **Er hält sich nicht an Regeln, die nur als Text existieren.** Nicht aus Ungehorsam — eine Regel,
   die nur im Text steht, erzwingt nichts.
4. **Er meldet „fertig", wo „ungeprüft" richtig wäre.** Ein Statuscode 200 beweist nichts, ein
   Prüfskript ohne Voraussetzung meldet Grün.

Alle vier lassen sich mit Dateien im Repo statt mit Disziplin angehen. Genau das steht hier.

## Der Kern in fünf Sätzen

1. Arbeit, die größer ist als ein Commit, bekommt eine **Sprint-Datei** — und diese Datei ist
   zugleich der Stand, nicht bloß ihre Beschreibung.
2. Jede Datei, die ein Sprint schreiben darf, steht in seinem **Write-Scope**. Wer außerhalb
   schreiben will, hält an.
3. Jede Regel hat einen richtigen Ort: **Anweisungsdatei, Hook, Skill oder Command** — und am
   falschen Ort wirkt sie nicht.
4. Was **nie** passieren darf, gehört in einen Hook. Ein Text ist ein Vorschlag an ein Sprachmodell.
5. Wer einen Schritt auslässt, **nennt ihn vorher.** Ein unprotokollierter Skip ist von einer
   übersehenen Lücke nicht zu unterscheiden.

## Einordnung

Spec-driven Development kennt drei Reifegrade: **Spec-first** — einmal vor der Arbeit spezifiziert,
danach liegt das Dokument still. **Spec-anchored** — die Spezifikation wird mitgeführt und beim
Abschluss fortgeschrieben. **Spec-as-Source** — Menschen editieren nur noch die Spezifikation, nie
den Code.

Diese Sammlung ist **Spec-anchored**, und das ist eine Entscheidung, keine Zwischenstufe. Spec-first
scheitert daran, dass das Dokument nach dem dritten Tag nicht mehr stimmt und niemand es merkt.
Spec-as-Source setzt voraus, dass generierter Code nie von Hand angefasst wird — eine Annahme, die
in gewachsenen Kundenprojekten nicht trägt. Hier ist die Sprint-Datei der Stand selbst, nicht dessen
Ankündigung: Sie wird beim Abschluss um das tatsächliche Ergebnis ergänzt und bleibt als
Begründungsspur zum Diff liegen.

Was das gegenüber SpecKit, BMAD, OpenSpec, GSD und Kiro bedeutet — und wann eines der fünf die
bessere Wahl ist —, steht in [07 — Verortung](methode/07_Verortung.md).

## Was drin ist

```
methode/     die dreizehn Dokumente — das Warum
vorlagen/    PLAN.md, Sprint-Datei, Anweisungsdatei, Entscheidung — das Was
commands/    /sprint-planen · /sprint-starten · /sprint-abschliessen · /review-aenderungen
hooks/       Guard gegen geschützte Daten + Turn-Ende-Signal, mit Testsuite und Rot-Beweis
werkzeuge/   Herkunfts-Gate: prüft vor einer Veröffentlichung auf Kundenbezug; Sammelskript für Changelog-Fragmente
untersuchungen/  Untersuchungen und Bestandsaufnahmen mit dokumentierten Messverfahren und ausgewiesenen Aussagegrenzen
praxisfaelle/    Fallkarten aus der Praxis, nachgestellt und mit Rot-Beweis (PF-01, PF-05, PF-25, PF-29, PF-35)
beispiele/   eine ausgefüllte Sprint-Datei, frei erfunden
```

| Dokument | Beantwortet |
|---|---|
| [01 — Sprintplan mit Write-Scope](methode/01_Sprintplan-und-Write-Scope.md) | Wie überlebt ein Vorhaben den Kontext-Reset? |
| [02 — Schichten: Anweisung, Hook, Skill, Command](methode/02_Schichten-Anweisung-Hook-Skill.md) | Wohin gehört welche Regel, damit sie wirkt? |
| [03 — Kontext-Budget](methode/03_Kontext-Budget.md) | Was in eine Datei gehört, die immer im Kontext steht |
| [04 — Deterministische Guards](methode/04_Deterministische-Guards.md) | Was gehört in Code statt in einen Text? |
| [05 — Verifikation statt Behauptung](methode/05_Verifikation-statt-Behauptung.md) | Wann ist „fertig" belegt? |
| [06 — Herkunft und Weitergabe](methode/06_Herkunft-und-Weitergabe.md) | Was aus Kundenarbeit darf frei werden — und wie ohne zwei driftende Fassungen? |
| [07 — Verortung](methode/07_Verortung.md) | Was machen SpecKit, BMAD, OpenSpec, GSD und Kiro — und was bleibt hier übrig? |
| [08 — Spezifikationsgüte](methode/08_Spezifikationsguete.md) | Woran erkennt man, ob eine Spec taugt? |
| [09 — Systembeschreibung](methode/09_Systembeschreibung.md) | Woher weiß der Assistent, was die Anwendung überhaupt ist? |
| [10 — Fremdtext ist Daten](methode/10_Fremdtext-ist-Daten.md) | Was tun, wenn der Assistent Text liest, den Fremde geschrieben haben? |
| [11 — Nahtstellen-Register](methode/11_Nahtstellen-Register.md) | Wie verhindert man, dass derselbe Fehler zwischen zwei Werkzeugen zweimal passiert? |
| [12 — Lernschleife](methode/12_Lernschleife.md) | Wie werden belegte Fehler zu wirksamen Prüfregeln? |
| [13 — Agentengedächtnis](methode/13_Agentengedaechtnis.md) | Wie bleiben Einträge im Gedächtnis eines Assistenten prüfbar und widerrufbar? |

## Anfangen — der kleinste sinnvolle Schritt

Nicht alles auf einmal. Die Reihenfolge, die sich bewährt hat:

**1. Der Guard, bevor irgendetwas anderes — als Paar mit dem pre-commit-Hook.** Er ist der einzige
Teil, dessen Fehlen echten Schaden anrichten kann. `neu` kopiert nur, was fehlt; Vorhandenes bleibt
unverändert. `.gitleaks.toml` ist die Scanner-Konfiguration für Schicht 2 und 3, und ohne den
Scanner `gitleaks` blockiert der pre-commit:

```bash
neu() {
  if [ -e "$2" ] || [ -L "$2" ]; then echo "VORHANDEN, nicht kopiert: $2"; return 0; fi
  mkdir -p "$(dirname "$2")" && cp "$1" "$2" && chmod "$3" "$2"
}
neu hooks/guard-geschuetzte-daten.sh .claude/hooks/guard-geschuetzte-daten.sh 755
neu hooks/stop-git-status.sh .claude/hooks/stop-git-status.sh 755
neu hooks/settings.json.vorlage .claude/settings.json 644
neu hooks/geschuetzte-pfade.vorlage .claude/geschuetzte-pfade 644
neu hooks/pre-commit.vorlage .git/hooks/pre-commit 755
neu hooks/pre-merge-commit.vorlage .git/hooks/pre-merge-commit 755
neu hooks/gitleaks.toml.vorlage .gitleaks.toml 644
brew install gitleaks
hooks/tests/test-guard.sh
```

**Leeres Projekt:** Es erscheint keine Zeile „VORHANDEN“, der Einbau ist damit vollständig.
**Bestehendes Projekt:** Jede Zeile „VORHANDEN“ nennt eine Datei, die unverändert geblieben ist. Der
Schutz fehlt dort, bis du sie zusammenführst. Wie das je Datei geht, steht in
[hooks/README.md — Bestehendes Projekt](hooks/README.md#bestehendes-projekt-zusammenführen).

Beide gehören zusammen. Der Werkzeug-Guard prüft den **Befehl** des Assistenten: Er blockt
`git add` und `git commit` mit Pfaden oder `-a`, wenn sie eine geschützte Datei neu stagen würden.
Was schon im Index liegt, lässt er bei jedem Befehl durch — das fängt erst der
pre-commit-Hook, der den **Index** prüft und zusätzlich einen Secret-Scanner über die Inhalte
laufen lässt. Beide sind lokal umgehbar. Die dritte Schicht liegt auf dem Server
(`hooks/ci-secret-scan.yml.vorlage`, dazu Push Protection und Branch-Schutz). Zusammen senken die
drei das Risiko; eine Sperre gegen jeden Datenabfluss ist keine davon:

| Schicht | Fängt | Fängt nicht | Umgehung | Gegenmittel |
|---|---|---|---|---|
| **1 Werkzeug-Guard** | `git add`/`git commit` des Assistenten, die eine geschützte Datei erfassen würden | Befehle außerhalb des Assistenten-Werkzeugs; geschützte Dateien, die schon unverändert im Index liegen (bei jedem Befehl); Geheimnisse in harmlos benannten Dateien | Terminal, Skript | Schicht 2 |
| **2 pre-commit** (Guard `--staged` + gitleaks; dazu pre-merge-commit) | `git commit` und automatische Merges (getestet): geschützte Pfade und Inhaltsmuster | Commits ohne installierte Hooks; Cherry-Pick und Rebase ohne Konflikt sowie `git commit-tree` (lösen weder pre-commit noch pre-merge-commit aus); Inhalte ohne bekanntes Muster | `--no-verify`; `LEITPLANKEN_SCANNER=optional` (nur Scanner bzw. Pfadregeln, mit Warnung) | Schicht 3 |
| **3 Server** (CI-Check `secret-scan`, Push Protection, Branch-Schutz) | Commits in PRs und auf `main` samt Merge-Diffs, egal mit welchem Werkzeug entstanden; bei fehlender Basis die ganze Historie (nur im vollständigen Klon; flacher Klon, Grafts oder Replace-Refs brechen ab) | was nie gepusht wird; der CI-Check blockt den Merge, nicht den Push | Push Protection mit Begründung (Audit-Log); Admins am Branch-Schutz vorbei, solange nicht eingeschlossen | Geheimnis widerrufen; Audit-Log; Admins einschließen |

Einzelheiten, Belege und Quellen: [hooks/README.md — Drei Schichten](hooks/README.md#drei-schichten).

Dann die Schutzmuster auf dein Projekt setzen. Die Vorgaben decken Secrets ab, **nicht deine
Kundendaten**.

**2. Die Anweisungsdatei kürzen.** Vorlage nach `AGENTS.md` (für Claude Code dazu die Brücke
`CLAUDE.md`), Richtwert 200 Zeilen. Was rausfliegt,
wandert in einen Skill und hinterlässt einen Anker.

**3. Der erste Sprint.** Beim nächsten Vorhaben, das größer ist als ein Commit. Vorhandene Dateien
überschreibt der Block nicht, er meldet sie:

```bash
neu() {
  if [ -e "$2" ] || [ -L "$2" ]; then echo "VORHANDEN, nicht kopiert: $2"; return 0; fi
  mkdir -p "$(dirname "$2")" && cp "$1" "$2" && chmod "$3" "$2"
}
neu vorlagen/PLAN.md docs/plan/PLAN.md 644
neu vorlagen/sprint-NN.md docs/plan/sprint-NN.md 644
for datei in commands/*.md; do neu "$datei" ".claude/$datei" 644; done
```

Dann `/sprint-planen <dein Vorhaben>`. Wie eine ausgefüllte Sprint-Datei am Ende eines Abschnitts
aussieht, zeigt ein [frei erfundenes Beispiel](beispiele/sprint-04-raumbuchung-ueberschneidung.md).

**4. Alles andere später.** Wer mit allen vier Schritten gleichzeitig anfängt, hört nach dem zweiten
auf.

**Wenn du selbst aus Kundenarbeit destillierst:** vor der ersten Veröffentlichung
[06 — Herkunft und Weitergabe](methode/06_Herkunft-und-Weitergabe.md) lesen und das Gate scharf
stellen. In `.herkunft-begriffe` gehören die eigenen Kunden:

```bash
[ -e .herkunft-begriffe ] || cp werkzeuge/herkunft-begriffe.vorlage .herkunft-begriffe
werkzeuge/herkunft-check.sh
```

Wer Fälle aus dem eigenen Betrieb veröffentlicht (wie in `praxisfaelle/`), legt zusätzlich die
Namen des Betriebs fest; für `praxisfaelle/` verlangt das Gate diese zweite Liste:

```bash
[ -e .herkunft-begriffe-infrastruktur ] || cp werkzeuge/herkunft-begriffe-infrastruktur.vorlage .herkunft-begriffe-infrastruktur
werkzeuge/herkunft-check.sh praxisfaelle
```

## Mit anderen Assistenten

Die Methode steckt in Dateien, nicht im Modell — Sprint-Datei, Write-Scope, Entscheidungsvorlage,
Prüflisten, Rot-Beweis und Herkunfts-Gate funktionieren mit jedem Assistenten, der Dateien liest
und schreibt. Werkzeugabhängig sind nur die Stellen, an denen sich das Werkzeug einhängen lässt:

| Baustein | Claude Code | Codex | Cursor, Copilot u. a. |
|---|---|---|---|
| Anweisungsdatei | `CLAUDE.md` als Brücke mit `@AGENTS.md` ([Vorlage](vorlagen/CLAUDE.md)) | `AGENTS.md` ([Vorlage](vorlagen/AGENTS.md)) | `AGENTS.md` wird von den meisten gelesen |
| Guard vor dem Befehl | `PreToolUse` in `.claude/settings.json` | `PreToolUse` in `.codex/hooks.json` — gleiches Eingabeformat, gleicher Exit-Code, **derselbe Guard ohne Änderung** | — |
| Guard vor dem Commit | `hooks/pre-commit.vorlage` → `.git/hooks/pre-commit`, dazu `pre-merge-commit.vorlage` | ebenso | ebenso — greift bei `git commit` und automatischen Merges, egal wer sie auslöst |
| Slash-Commands | `.claude/commands/` | als Prompt-Datei verwendbar | als Prompt-Datei verwendbar |
| Ausgang sperren ([10](methode/10_Fremdtext-ist-Daten.md)) | `permissions` deny/ask | Sandbox- und Freigabestufen | je nach Werkzeug |

**Codex:** Auch hier kopiert `neu` nur, was fehlt.

```bash
neu() {
  if [ -e "$2" ] || [ -L "$2" ]; then echo "VORHANDEN, nicht kopiert: $2"; return 0; fi
  mkdir -p "$(dirname "$2")" && cp "$1" "$2" && chmod "$3" "$2"
}
neu hooks/guard-geschuetzte-daten.sh .codex/hooks/guard-geschuetzte-daten.sh 755
neu hooks/codex-hooks.json.vorlage .codex/hooks.json 644
neu hooks/geschuetzte-pfade.vorlage .codex/geschuetzte-pfade 644
```

Meldet `neu` eine Datei als „VORHANDEN“, dort
[zusammenführen](hooks/README.md#bestehendes-projekt-zusammenführen).

Die Vorlage ruft den Guard über `git rev-parse --show-toplevel` auf, nicht über einen relativen
Pfad: Codex startet Hooks im Arbeitsverzeichnis der Sitzung, und ein Hook, der nicht gefunden wird,
gilt dort als fehlgeschlagen — der Befehl läuft trotzdem. Live geprüft mit `codex-cli` 0.154.0:
Aus einem Unterordner gestartet, blockt der Guard `git add -A` neben einer `.env`. Zweite Falle:
Hooks aus `.codex/hooks.json` lädt Codex nur, wenn das Projekt als vertrauenswürdig eingestuft
ist (laut Codex-Doku); sonst ist der Guard dort schlicht nicht aktiv.

**Jeder andere Assistent — und jeder Mensch:** den Guard ablegen (`.claude/hooks/`,
`.codex/hooks/` oder `.githooks/`) und den pre-commit-Hook einhängen, dazu pre-merge-commit für
Merges, die Git ohne Konflikt selbst abschließt. Ohne den Scanner `gitleaks` blockiert der
pre-commit:

```bash
neu() {
  if [ -e "$2" ] || [ -L "$2" ]; then echo "VORHANDEN, nicht kopiert: $2"; return 0; fi
  mkdir -p "$(dirname "$2")" && cp "$1" "$2" && chmod "$3" "$2"
}
neu hooks/guard-geschuetzte-daten.sh .githooks/guard-geschuetzte-daten.sh 755
neu hooks/geschuetzte-pfade.vorlage .geschuetzte-pfade 644
neu hooks/gitleaks.toml.vorlage .gitleaks.toml 644
neu hooks/pre-commit.vorlage .git/hooks/pre-commit 755
neu hooks/pre-merge-commit.vorlage .git/hooks/pre-merge-commit 755
brew install gitleaks
```

Auch hier gilt: Was als „VORHANDEN“ gemeldet wird,
[zusammenführen](hooks/README.md#bestehendes-projekt-zusammenführen).

Der pre-commit-Hook prüft den Index statt eines Befehls (`guard-geschuetzte-daten.sh --staged`)
und greift damit unabhängig davon, wer `git commit` aufruft. Cherry-Pick und Rebase ohne Konflikt
sowie `git commit-tree` lösen ihn nicht aus, und er ist mit `--no-verify` umgehbar —
deshalb ergänzt er den Werkzeug-Hook, statt ihn zu ersetzen: Der eine greift vor dem Befehl, der
andere, bevor etwas Geschichte wird.

## Woher das kommt

**Wirkarchitektur** heißt: Strukturen bauen,
die tatsächlich etwas bewirken — nicht solche, die im Dokument richtig aussehen. Diese Sammlung ist
die Arbeitsweise dahinter, und sie ist entlang derselben Frage geschnitten: **wirkt die Regel dort,
wo sie steht?** Eine Vorschrift, die nur als Text dasteht, ist eine Bitte. Ein Guard, der die Wirkung
eines Befehls prüft, wirkt im geprüften Ausschnitt.

Der Stoff kommt aus der Praxis eines Ein-Personen-Beratungsbetriebs, der Kundensoftware mit
KI-Unterstützung baut — also aus Projekten, in denen es keine zweite Person gibt, die den Fehler bemerkt, und kein Team,
das Prozess-Disziplin erzwingt. Deshalb der Zuschnitt: **so wenig Zeremonie wie möglich, aber die
harten Grenzen in Code.**

Die Sprint-Vorlage kommt aus **Kundenarbeit in geregelten Umgebungen** — dort, wo Belege
nicht optional sind, weil Informationssicherheits-Assessments, Datenschutz-Nachweise und
Kundenaudits danach fragen. Ihre Abschnitte sind entlang der Fragen geschnitten, die in
solchen Prüfungen tatsächlich gestellt werden: Welche Daten? Wer durfte schreiben? Welche
Zugänge, wie lange? Wer hat freigegeben? Was wurde ausgelassen — und wer hat das Restrisiko
abgenommen?

Der Grundgedanke „ein Arbeitsabschnitt = eine Datei, die zugleich der Zustand ist" ist
angeregt durch die Plan-First-Orchestrierung von
[CC_GodMode](https://github.com/cubetribe/ClaudeCode_GodMode-On) (Dennis Westermann) — dort
eingebettet in ein umfangreiches Agenten-System mit eigener Toolchain. Umsetzung, Schnitt
und Nachweislogik hier sind eigenständig: kein Zustandsschema, kein Agenten-Ensemble, keine
Laufzeit. Die Datei im Repo ist der Zustand.

## Mitmachen

Verbesserungen gern als Pull-Request, Kritik als Issue. Was hier steht, ist bewusst **schmal und
begründet** — ein Vorschlag wird eher aufgenommen, wenn er einen konkreten Fehlschlag beschreibt, den
er verhindert hätte. Siehe [CONTRIBUTING.md](CONTRIBUTING.md).

## Was das hier nicht ist

- **Kein Compliance-Framework.** „Leitplanken" meint hier Entwicklungspraxis, nicht EU AI Act,
  Risikoklassen oder Nutzungsrichtlinien fürs Unternehmen. Wer das sucht, ist im falschen Repo.
- **Kein Agenten-Framework.** Es installiert nichts und startet nichts.
- **Kein Ersatz für Code-Review.** Es sorgt dafür, dass es etwas Prüfbares gibt.
- **Keine Garantie.** Apache-2.0, ohne Gewährleistung — wie jede Methode gilt sie, bis sie in deinem
  Projekt nicht mehr gilt. Dann gehört sie angepasst, nicht befolgt.
