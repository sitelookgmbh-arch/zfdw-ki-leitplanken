# Hooks — Grenzen, die nicht abwägen

Ein Hook ist ein Skript, das vor (oder nach) einem Werkzeugaufruf läuft. Er liest keinen Kontext,
wägt nichts ab und lässt sich nicht überreden. Genau deshalb gehört dort hin, was **nie** passieren
darf. Begründung: [04 — Deterministische Guards](../methode/04_Deterministische-Guards.md).

## Inhalt

| Datei | Typ | Wirkung |
|---|---|---|
| `guard-geschuetzte-daten.sh` | PreToolUse (Bash) | Blockt `git add` und `git commit -a`/`git commit <pfad>`, wenn der Befehl eine geschützte Datei erfassen würde — auch beim Bulk-Add, bei dem der Dateiname im Befehl gar nicht vorkommt |
| `stop-git-status.sh` | Stop | Zeigt am Ende jedes Schritts, was tatsächlich geändert wurde |
| `settings.json.vorlage` | — | Verdrahtung beider Hooks für Claude Code |
| `codex-hooks.json.vorlage` | — | Verdrahtung des Guards für Codex (`.codex/hooks.json`) |
| `pre-commit.vorlage` | git pre-commit | Schicht 2: derselbe Guard mit `--staged` (Pfade im Index), danach gitleaks gegen den Index (Inhalte und Pfadregeln); greift bei `git commit`, egal wer committet; blockiert ohne gitleaks, ohne oder mit leerer `.gitleaks.toml` und wenn die Kanarienprobe nicht anschlägt |
| `pre-merge-commit.vorlage` | git pre-merge-commit | Schicht 2 für Merges, die Git ohne Konflikt selbst abschließt (dort läuft kein pre-commit); ruft den installierten pre-commit-Hook auf |
| `gitleaks.toml.vorlage` | — | Scanner-Konfiguration (als `.gitleaks.toml`): Standardregeln plus je eine Pfadregel pro Muster aus `geschuetzte-pfade.vorlage` |
| `ci-secret-scan.yml.vorlage` | GitHub Actions | Schicht 3: Secret-Scan der neuen Commits als Check `secret-scan`, gitleaks-Binary per SHA-256 gepinnt; die Schritte rufen `ci-secret-scan.sh` auf |
| `ci-secret-scan.sh` | — | Logik der Schicht 3, lokal testbar: Prüfsumme, Kanarienprobe, Selbsttest (Token und `.env` getrennt nach Datei und Regel-ID), Scan mit Merge-Diffs, Revisionsprüfung und Zählprüfung |
| `geschuetzte-pfade.vorlage` | — | Schutzmuster, projektspezifisch zu setzen |
| `tests/test-guard.sh` | — | 309 Fälle (unter Linux 308) plus Kontextproben mit zwei Repos und einer isolierten Fixture (bash und zsh) (`tests/test-git-kontext.sh`) — inkl. gezieltem `git add`, `git -C <pfad>` (gemessen im Zielverzeichnis), Positivliste, Codex-Eingabeformat, `--staged` und der Verdrahtung beider Vorlagen aus einem Unterordner |
| `tests/test-verhaltensvergleich.py` | — | Exitcode-Vergleich mit `e983bd6`: ursprüngliche 72 Fälle und feste Shell-Beispiele; jede gewollte Abweichung ist nach Befehl, Fixture-Zustand und Anzahl begründet; benötigt Python 3 und die Git-Historie |
| `tests/test-einbau.sh` | — | Führt die Befehlsblöcke aus `README.md` und dieser Datei in Wegwerf-Projekten aus, unter bash und im interaktiven zsh: leeres Projekt vollständig, vorhandene Dateien unverändert |
| `tests/rot-beweis.sh` | — | Rot-Beweis: absichtlich kaputte Guards (Anzahl gibt das Skript am Ende aus), die Suite muss jeden bemerken |
| `tests/test-werkzeuge.sh` | — | Schichten 2 und 3: pre-commit echt (fail-closed, Ausweg, Guard zuerst, erfundener Schlüssel, leere/fehlende Konfiguration, Standardregeln aus), automatischer Merge mit und ohne pre-merge-commit, Abgleich der Pfadregeln gegen die Glob-Logik des Guards, `ci-secret-scan.sh` ausgeführt gegen Fixture-Repos (fehlende Basis/Kopf, Token nur im Merge-Ergebnis, Zählprüfung), Abbruch im flachen Klon; ohne gitleaks sichtbar „uebersprungen“ |
| `tests/rot-beweis-scanner.sh` | — | Rot-Beweis für Vorlagen und Konfigurationen der Schichten 2 und 3 (braucht gitleaks; läuft im Workflow `secret-scan.yml`) |

## Einbau

Werkzeug-Guard und pre-commit-Hook sind das **Standardpaar** — der eine ohne den anderen lässt
eine bekannte Lücke offen (siehe [Grenzen](#grenzen)). `neu` kopiert nur, was fehlt.

`secret-scan.yml` ist Schicht 3 und wird danach Pflicht-Check; `hooks/ci-secret-scan.sh` bleibt dafür
unter `hooks/`. `gitleaks` gibt es auch als Release-Binary; ohne Scanner blockiert der pre-commit.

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
neu hooks/ci-secret-scan.yml.vorlage .github/workflows/secret-scan.yml 644
brew install gitleaks
```

In einem leeren Projekt ist der Einbau damit vollständig. In einem bestehenden nennt `neu` jede
Datei, die schon da war und deshalb unverändert blieb. Die Pfadregeln in `.gitleaks.toml` und die
Muster in `geschuetzte-pfade` gleich halten.

### Bestehendes Projekt: zusammenführen

Solange eine gemeldete Datei nicht zusammengeführt ist, fehlt dieser Teil des Schutzes.

- **`.claude/settings.json`** (für Codex `.codex/hooks.json` mit `codex-hooks.json.vorlage`): die
  Einträge der Vorlage an die vorhandenen anhängen. Der Befehl schreibt eine zweite Datei; erst
  vergleichen, dann von Hand übernehmen:

  ```bash
  jq -s '.[0] as $da | .[1].hooks as $dazu | $da | .hooks = (($da.hooks // {}) as $h
    | $h + ($dazu | with_entries(.value = (($h[.key] // []) + .value))))' \
    .claude/settings.json hooks/settings.json.vorlage > .claude/settings.json.neu
  diff .claude/settings.json .claude/settings.json.neu
  ```
- **`geschuetzte-pfade`:** Es gelten nur die Muster dieser Datei, nicht zusätzlich die Vorgaben.
  Diese Zeilen der Vorlage fehlen noch:
  `grep -vxF -f .claude/geschuetzte-pfade hooks/geschuetzte-pfade.vorlage`.
- **`.git/hooks/pre-commit` und `pre-merge-commit`:** die Vorlage unter eigenem Namen daneben legen
  (`neu hooks/pre-commit.vorlage .git/hooks/pre-commit-leitplanken 755`) und aus dem vorhandenen
  Shell-Hook aufrufen. Diese Zeile gehört dort vor das erste `exit` oder `exec`:
  `"$(git rev-parse --git-path hooks/pre-commit-leitplanken)" || exit 1`.

  Für `pre-merge-commit` ebenso mit `pre-merge-commit-leitplanken`. Verwaltet ein Werkzeug die
  Hooks oder ist `core.hooksPath` gesetzt (`git config core.hooksPath`), liest Git `.git/hooks`
  womöglich nicht; dann gehört der Aufruf in die Konfiguration dieses Werkzeugs bzw. in jenen Ordner.
- **`.gitleaks.toml`:** die `[[rules]]`-Blöcke der Vorlage übernehmen. Der pre-commit lässt nur die
  Schlüssel der [Positivliste](#drei-schichten) zu; eine vorhandene Allowlist oder eigene
  Inhaltsregel blockiert ihn, bis sie entfernt oder die Positivliste erweitert ist.
- **`guard-geschuetzte-daten.sh`, `stop-git-status.sh`, `secret-scan.yml`:** Eine ältere Fassung
  aus diesem Repo nach einem Vergleich (`diff`) ersetzen; eine eigene Datei gleichen Namens behalten
  und die Vorlage unter anderem Namen ablegen.

Die drei Schichten und was jede fängt: [Drei Schichten](#drei-schichten).

**Die Vorlage ruft die Hooks über `"$CLAUDE_PROJECT_DIR"` auf, nicht über einen relativen Pfad.**
Claude Code startet einen Hook im aktuellen Arbeitsverzeichnis der Sitzung — nach einem `cd sub`
also in `sub/`. Ein relativer Pfad `.claude/hooks/…` wird dort nicht gefunden, der Hook startet
nicht. Was dann geschieht, hängt von `onFailure` ab: Mit `"onFailure": "block"`, wie in der Vorlage,
sperrt eine Version, die den Schlüssel kennt. Ohne ihn oder in einer älteren Version läuft der
Befehl durch (Versionen und Quellen: [Zeitlimit und Abbruch](#grenzen)). `$CLAUDE_PROJECT_DIR` zeigt immer auf die Projektwurzel, in der die Sitzung begann. Die
Anführungszeichen gehören dazu, sonst bricht ein Pfad mit Leerzeichen. Die Codex-Vorlage löst
dasselbe über `$(git rev-parse --show-toplevel)`. Beide Verdrahtungen prüft
`tests/test-guard.sh` aus einem Unterordner heraus, mit Gegenprobe gegen den relativen Pfad.

Für Codex und für den pre-commit-Hook: siehe [Mit anderen Assistenten](../README.md#mit-anderen-assistenten).
Die Schutzmuster sucht der Guard in `.claude/geschuetzte-pfade`, `.codex/geschuetzte-pfade` oder
`.geschuetzte-pfade` — die erste gefundene gilt. Leerraum am Anfang und Ende einer Zeile entfällt,
Leerzeichen im Muster zählen: `kunden daten/*` schützt den Ordner `kunden daten`.

Dann die Schutzmuster auf das Projekt setzen — **das ist der Schritt, der zählt.** Die Vorgaben
decken Secrets ab, nicht deine Kundendaten.

Danach die Suite laufen lassen: `hooks/tests/test-guard.sh` — und nach Änderungen an der Suite selbst `hooks/tests/rot-beweis.sh`.
Der Rot-Beweis läuft nur im vollständigen Klon dieses Repos, nicht im eigenen Projekt.
In diesem Repo laufen beide zusätzlich bei jedem PR und jedem Push auf `main` unter Linux
(`.github/workflows/tests.yml`). Schicht 2 und 3 prüfen hier `hooks/tests/test-werkzeuge.sh` und
`hooks/tests/rot-beweis-scanner.sh` im Workflow `.github/workflows/secret-scan.yml` (Job
`scanner-tests`, mit gitleaks); der Job `secret-scan` dort ist die Vorlage, angewandt auf dieses Repo.

## Drei Schichten

Keine Schicht allein ist die Sicherung. Jede fängt etwas, das die vorige nicht sieht, und jede hat
eine bekannte Umgehung, die die nächste abfängt. Belege: die Proben in `tests/test-werkzeuge.sh`,
der Selbsttest im CI-Job und die verlinkte GitHub-Doku.

| Schicht | Fängt | Fängt nicht | Umgehung | Gegenmittel |
|---|---|---|---|---|
| **1 Werkzeug-Guard** (`PreToolUse`, `guard-geschuetzte-daten.sh`) | `git add`/`git commit` des Assistenten, die eine geschützte Datei erfassen würden, gemessen per Trockenlauf | Befehle außerhalb des Assistenten-Werkzeugs; geschützte Dateien, die schon unverändert im Index liegen (bei jedem Befehl); Geheimnisse in harmlos benannten Dateien | Befehl im Terminal oder in einem Skript | Schicht 2 |
| **2 pre-commit** (`pre-commit.vorlage`: Guard `--staged`, dann gitleaks; dazu `pre-merge-commit.vorlage`) | lokale Commits über `git commit` und Merges, die Git ohne Konflikt selbst abschließt (beides getestet): geschützte Pfade im Index und Inhaltsmuster wie Tokens und Schlüssel | Commits ohne installierte Hooks; Wege, die keinen dieser beiden Hooks auslösen: Cherry-Pick und Rebase ohne Konflikt (Proben W12, W12b), ebenso `git commit-tree` (einmal gemessen mit git 2.50.1, nicht in der Suite); Inhalte, für die der Scanner kein Muster hat | `git commit --no-verify`, `git merge --no-verify`; `LEITPLANKEN_SCANNER=optional` (nur der Scanner bzw. die Pfadregeln entfallen, mit Warnung; der Guard läuft) | Schicht 3 |
| **3 Server** (Check `secret-scan` aus `ci-secret-scan.yml.vorlage`, GitHub Push Protection, Branch-Schutz) | die Commits eines Pull Requests (`base..head`) und eines Pushes auf `main` (`before..after`), Merge-Commits mit ihrem Diff, egal mit welchem lokalen Werkzeug sie entstanden (Pfade und Inhalte); fehlt die Basis im Checkout (etwa nach einem Force-Push), die ganze Historie bis zum Kopf — vorausgesetzt, der Klon ist vollständig; ein flacher Klon oder Grafts/Replace-Refs brechen ab; Push Protection blockt Pushes mit erkannten Inhaltsmustern | was nie gepusht wird. Der CI-Check blockt den Merge, nicht den Push: Ein Geheimnis in einem Branch liegt dann schon auf dem Server. Push Protection prüft laut GitHub-Doku Inhaltsmuster, eine Pfadregel nennt die Doku nicht | Push Protection: Schreibberechtigte mit Begründung (Eintrag im Audit-Log, Alert); Branch-Schutz: Admins, solange „Do not allow bypassing“ aus ist | gefundene Geheimnisse widerrufen, nicht nur löschen; Audit-Log lesen; Admins in den Branch-Schutz einschließen |

- **Pfade in Schicht 2 und 3:** Die Standardregeln von gitleaks sehen keine Pfade; eine `.env` mit
  harmlosem Inhalt fällt ihnen nicht auf (Probe). Deshalb spiegelt `.gitleaks.toml` die Muster aus
  `geschuetzte-pfade` als Pfadregeln. Sie werden nicht gelesen, sondern gespiegelt: Wer die Muster
  ändert, ändert beide Dateien. Der Abgleichtest (`tests/test-werkzeuge.sh`, Teil A) prüft für jedes
  Muster und für Grenzfälle, dass Guard und gitleaks dieselben Pfade treffen. Er prüft die
  mitgelieferten Muster, nicht die eigenen eines Projekts; dafür gibt es die Probe unter
  [Warum es Tests gibt](#warum-es-tests-gibt).
- **Fail-closed:** Fehlt gitleaks, blockiert der pre-commit (wie der Guard ohne `jq`). Der einzige
  Ausweg ist ausdrücklich: `LEITPLANKEN_SCANNER=optional`; jeder andere Wert lockert nichts.
- **Grün heißt geprüft — soweit die Proben reichen:** Vor jedem Scan muss ein zur Laufzeit
  erfundener Token mit derselben Konfiguration erkannt werden (Kanarienprobe, lokal und in der CI).
  Das fängt eine leere Konfiguration und einen wirkungslosen oder defekten Scanner (Proben W7,
  W8, C5). Abgeschaltete Standardregeln und per `path` entwertete Inhaltsregeln sperrt schon die
  Positivliste (W8b, W17, C12). In der CI kommt ein Selbsttest dazu, der Token (Regel `github-pat`) und
  `.env` (Pfadregel) getrennt nachweist (C6). Eine Regel, die nur für andere Tokenformate
  ausfällt, fangen beide nicht.
- **Positivliste der Konfiguration:** Eine Allowlist in `.gitleaks.toml` (etwa mit `paths`) ließe
  Funde still fallen, und weder Kanarienprobe noch Selbsttest sähen es; `[extend] path` zöge eine
  fremde, ungeprüfte Konfiguration nach. Statt verbotene Schreibweisen aufzuzählen, liest ein
  TOML-Parser (`tomllib`, Python ≥ 3.11) die Datei, und erlaubt ist nur, was diese Vorlagen nutzen:
  `title`, `[extend]` mit genau `useDefault = true`, `[[rules]]` mit `id`, `description` und
  `path`. Jeder andere Schlüssel blockiert mit seinem Pfad; der Parser normalisiert Punkt-Schlüssel,
  Anführungszeichen und Escapes. In der CI ist das Pflicht (W14, C11: sieben Schreibweisen aus der
  Codex-Prüfung, alle blockiert).
  **Regel-IDs nur mit Präfix `geschuetzter-pfad-`:** Eine Regel mit der ID einer Standardregel
  (etwa `gitlab-pat`) und einem `path`, der nie trifft, ersetzt die Standardregel; ihr Token wird
  danach nicht mehr erkannt (Codex-Probe mit gitleaks 8.30.1). Deshalb verlangen beide Parser und
  die Textsperre das Präfix; die Standardregeln tragen es nicht (W17, C12).
  Lokal sucht der Hook `python3` bis `python3.11` mit `tomllib`; macOS bringt oft nur Python 3.9
  mit. Ohne `tomllib` gilt die Textsperre: dieselbe Positivliste, zeilenweise und strenger als
  TOML. Erlaubt sind nur Leer- und Kommentarzeilen, vor jeder Tabelle `title = "…"`, die Kopfzeile
  `[extend]` mit `useDefault = true` (Pflicht) und je `[[rules]]` die Zeilen
  `id = "geschuetzter-pfad-…"` (Pflicht), `description = "…"` und `path = '''…'''` (oder `'…'`),
  jede höchstens einmal. Texte ohne Backslash, keine mehrzeiligen Texte, keine Inline-Tabellen,
  keine Punkt- oder Anführungszeichen-Schlüssel. Jede andere Zeile blockiert, auch wenn TOML sie
  zuließe (W15, W18: auch eine eigene Regel mit `regex` ohne `[extend]`). Eigene Konfiguration
  und Vorlage gehen durch (W16). Eine einzelne Testzeile nimmt man zeilengenau aus:
  Kommentar `gitleaks:allow` oder Fingerprint in `.gitleaksignore` (gitleaks-README). Wer eine
  eigene Inhaltsregel braucht, erweitert die Positivliste in beiden Hooks und in der Textsperre,
  sichtbar im Review.
  **Grenze, Inhalte ohne bekanntes Muster:** Die Positivliste sichert nur, dass die
  Standardregeln vollständig wirken. Gefunden wird, was einem Muster dieser Regeln entspricht, und
  über die Pfadregeln, was in einer geschützten Datei liegt. Personendaten, Kundendaten oder
  Geheimnisse ohne bekanntes Format in einer gewöhnlichen Datei erkennt keine der drei Schichten.
  **Grenze, geerbte Ausnahmen:** Die eingebaute Standardkonfiguration, die `useDefault = true`
  einbindet, nimmt selbst Pfade aus, und die sieht diese Prüfung nicht. In gitleaks 8.30.1 sind
  es 25 Pfadmuster in der globalen Allowlist (u. a. Lockfiles, Binär-, Bild- und
  Schriftformate, `node_modules/`, bestimmte `vendor/`-Pfade, bekannte Bibliotheken wie
  `jquery.min.js`, `gitleaks.toml`), dazu Pfad-Ausnahmen in drei einzelnen Regeln. Nachlesen:
  `config/gitleaks.toml` im gitleaks-Repo am Tag der eingesetzten Version, Abschnitt
  `[[allowlists]]` (für 8.30.1:
  https://github.com/gitleaks/gitleaks/blob/v8.30.1/config/gitleaks.toml). C10 ist nur eine
  Beispielprobe: Sie überwacht `package-lock.json` und wird rot, wenn gitleaks dort etwas ändert.
  In einer einmaligen Probe wurde derselbe Token in `vendor/x.txt` und `x.min.js` gefunden; das
  gilt nicht für die ausgenommenen `vendor/`-Unterpfade und Bibliotheksnamen. Wer solche Dateien
  schützen muss, bräuchte eine Konfiguration ohne `useDefault`, mit eigenen Inhaltsregeln (nicht
  geprobt; die Positivliste müsste dafür erweitert werden).
- **Bereich in der CI:** Der Scan setzt einen vollständigen Klon voraus (`fetch-depth: 0`); in
  einem flachen Klon bricht er ab, weil `git rev-list` und Scanner dort dieselbe verkürzte
  Historie sähen und sich trotz Lücke einig wären (C8: Token in einem Zwischen-Commit, Klon mit
  Tiefe 1). Aus demselben Grund bricht er ab, wenn Grafts oder Replace-Refs die Elternstruktur
  ändern können: `GIT_GRAFT_FILE`, `GIT_REPLACE_REF_BASE` oder `GIT_NO_REPLACE_OBJECTS` gesetzt,
  `info/grafts` vorhanden oder `git replace -l` nicht leer (C8b Graft, C8c Replace-Ref: D wird zur
  Wurzel, der Klon ist nicht flach). Nicht abgedeckt ist ein Partial Clone (`--filter`): Er
  verkürzt nicht die Elternhistorie, lädt aber Inhalte erst bei Bedarf nach; ein Scan darin ist
  nicht geprobt. Fehlt die Kopf-Revision, blockiert der Scan. Fehlt die Basis (etwa nach einem
  Force-Push), scannt er die ganze Historie bis zum Kopf statt zu blockieren: Ein Force-Push ist
  auf Arbeitsbranches normal, und im vollständigen Klon lässt mehr scannen keine Lücke, nur mehr
  Laufzeit. Merge-Commits gehen mit ihrem Diff ein (`-m`), sodass ein Token, der erst bei der
  Auflösung entsteht, auffällt (C7). Die Zahl der gescannten Commits muss der Zahl aus
  `git rev-list --count` für den Bereich entsprechen, sonst ist der Check rot (C7, Zählprüfung).
- **Scanner austauschbar:** Die Aufrufe stehen in der pre-commit-Vorlage in zwei Funktionen
  (`scanner_staged`, `kanarie`), dazu die Prüfung, ob gitleaks vorhanden ist; `ci-secret-scan.sh`
  ruft den Scanner an drei Stellen auf. gitleaks ist laut
  README „feature complete“ und bekommt nur noch Sicherheits-Patches; Betterleaks (vom selben Team)
  hat ein eigenes Konfigurationsformat, eine Umstellung braucht eine eigene Prüfung.
- **Kein gitleaks-action:** Deren Lizenz ist seit v2 eine EULA, die Änderung und Weitergabe
  einschränkt. Die CI-Vorlage lädt das Binary und prüft es gegen einen fest eingetragenen SHA-256 —
  die `checksums.txt` desselben Releases schützt nicht gegen ein ausgetauschtes Release.
- **Pflicht-Check:** Erst ein Eintrag im Branch-Schutz macht `secret-scan` zur Bedingung für den
  Merge. Push Protection ist eine Repo-Einstellung; ob sie an ist, zeigt
  `gh api repos/<owner>/<repo> --jq .security_and_analysis`.
- Quellen: [gitleaks](https://github.com/gitleaks/gitleaks),
  [gitleaks-action](https://github.com/gitleaks/gitleaks-action),
  [Push Protection](https://docs.github.com/en/code-security/secret-scanning/introduction/about-push-protection),
  [Branch-Schutz](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-protected-branches/about-protected-branches)
  (gelesen 12.12.2026).

## Warum es Tests gibt

Der Guard ist die Komponente, die im Ernstfall als einzige zwischen Fehler und Schaden steht — und
er löst im Alltag nie aus. Wenn er kaputtgeht, merkt es niemand. Nach jeder Änderung am Guard oder
an den Vorlagen: Suite laufen lassen.

Die Suite prüft die Guard-Logik und die mitgelieferten Muster, nicht die eigenen Muster eines
Projekts. Für ein eigenes Muster eine Probedatei mit passendem Namen anlegen und `git add` am Guard
prüfen (Pfad je nach Einbau: `.claude/hooks/`, `.codex/hooks/` oder `.githooks/`), erwartet „Exit 2“:

```bash
touch kunden-probe.csv
printf '{"tool_input":{"command":"git add kunden-probe.csv"},"cwd":"%s"}' "$PWD" \
  | .claude/hooks/guard-geschuetzte-daten.sh; echo "Exit $?"
rm kunden-probe.csv
```

Danach dieselbe Pfadregel in `.gitleaks.toml` nachziehen.

Die Suite enthält bewusst **Nicht-Treffer**. Ein Guard mit vielen Fehlalarmen wird
erfahrungsgemäß umgangen; danach schützt er nicht mehr.

## Grenzen

- **Er sieht nur, was über das Werkzeug des Assistenten läuft.** Ein `PreToolUse`-Hook prüft
  Befehle, die der Assistent über sein Shell-Werkzeug absetzt. Ein Mensch im Terminal, ein anderes
  Werkzeug, eine IDE-Integration oder ein Skript, das selbst `git` aufruft, laufen an ihm vorbei.
- **Er prüft das Hinzufügen, nicht das Hinausgehen.** `git push` von Dateien, die bereits verfolgt
  sind, Kopieren, Hochladen, Einfügen in ein Chatfenster, Netzwerkaufrufe: Datenabfluss außerhalb
  von `git add`/`git commit` deckt er nicht ab.
- **Er prüft, was ein Befehl neu stagen würde, nicht den Index.** Liegt eine geschützte Datei
  schon unverändert im Index, lässt er jeden Befehl durch (Exit 0): `git commit` mit oder ohne
  `-a` und Pfade ebenso wie ein erneutes `git add` derselben Datei. Gemessen wird nur, was der
  Befehl hinzufügen würde, und das ist dann nichts. Diese ganze Klasse fängt der pre-commit-Hook
  (`--staged`), der bei jedem Commit den Index prüft. Deshalb gehören beide zusammen.
- **Deshalb ist er eine Schicht, nicht die Sicherung.** Der pre-commit-Hook schließt einen Teil der
  Lücke, weil er bei `git commit` greift, egal wer ihn auslöst, und mit `pre-merge-commit` auch
  bei automatischen Merges — Cherry-Pick und Rebase ohne Konflikt lösen ihn nicht aus (Proben W12, W12b),
  und wie jeder lokale Hook ist er mit `--no-verify` umgehbar. Was nicht ins entfernte Repo gelangen soll, braucht die
  Schicht darüber auf dem Server: Push Protection, der CI-Check `secret-scan` als Pflicht-Check und
  Branch-Schutz, der ohne diese Prüfung nicht mergen lässt (Vorlagen und Tabelle:
  [Drei Schichten](#drei-schichten)). Auch alle Schichten zusammen sind keine Sperre gegen jeden
  Datenabfluss: Was nicht über `git add`/`git commit` und einen Push läuft, sehen sie nicht
  (siehe oben).
- Der Guard prüft, was ein Befehl **bewirken** würde — nicht, was jemand meint. Gegen eine falsche
  fachliche Entscheidung hilft er nicht.
- **Welche Befehle den Index füllen.** Inventar mit git 2.50.1, je Befehl in einem Wegwerf-Repo
  ausgeführt:

  | Befehl | Guard |
  |---|---|
  | `git add`, `git stage` (Synonym) | gemessen |
  | `git commit -a`, `git commit <pfad>` | gemessen |
  | `git update-index` (mit und ohne `--add`) | gesperrt, nicht messbar |
  | `git apply` | läuft nur durch, wenn jedes Argument auf der Positivliste steht (unten); dann ändert es nur den Arbeitsbaum. Sonst gesperrt, etwa mit `--cached`, `--index`, `-3`/`--3way` oder `-N` (legt einen leeren Eintrag an) |
  | `git mv` | **nicht abgedeckt:** ändert den Pfad einer verfolgten Datei; das Ziel kann ein geschützter Name sein |
  | `git read-tree`, `git checkout <commit> -- <pfad>`, `git restore --staged`, `git reset <commit> -- <pfad>` | **nicht abgedeckt:** holen Inhalt, der schon im Repo liegt |
  | `git merge`, `pull`, `rebase`, `cherry-pick`, `revert`, `stash pop --index` | **nicht abgedeckt:** ebenso |
  | `git am` | **nicht abgedeckt:** übernimmt den Inhalt eines Patches und committet ihn |

  Was davon in einem Commit über `git commit` landet, prüft der pre-commit-Hook (`--staged`); für
  einen Merge-Commit, den Git selbst abschließt, tut es `pre-merge-commit`. Cherry-Pick, Revert und
  Rebase ohne Konflikt sowie `git am` lösen keinen von beiden aus, ein Fast-Forward ebenso wenig. Am Index vorbei speichern `git hash-object -w`, `git stash -u`,
  `git tag -F <datei>` und `git fast-import` Inhalt im Repo; auch sie sieht der Guard nicht.
- **Positivliste für `git apply`.** Eine Indexoption kann auch als Abkürzung (`--ca`), im Bündel
  (`-q3`), aus einem Glob (`--c?ched` neben einer Datei `--cached`), aus Klammern, Quotes oder einer
  Variable entstehen. Der Guard sucht sie deshalb nicht, sondern lässt nur durch, was vollständig aus
  diesen Teilen besteht:
  - **Optionen, einzeln und ausgeschrieben:** `--check`, `--stat`, `--numstat`, `--summary`, `--apply`,
    `-R`/`--reverse`, `-v`/`--verbose`, `-q`/`--quiet`, `-z`, `-p<zahl>`, `-C<zahl>`, `--reject`,
    `--recount`, `--unidiff-zero`, `--allow-empty`, `--allow-overlap`, `--no-add`, `--inaccurate-eof`,
    `--ignore-whitespace`, `--ignore-space-change`, `--whitespace=<wort>` sowie `--directory=`,
    `--exclude=` und `--include=` mit Zeichen aus `A-Z a-z 0-9 . _ / + -`.
  - **Patch:** ein Pfad aus denselben Zeichen, der nicht mit `-` beginnt; `-` für stdin; `--` vor Pfaden.
  - **Umleitungen** auf einen solchen Pfad (`<p.patch`, `>log`, `2>&1`, `&>log`) und ein
    Here-Document mit Begrenzer in einfachen Anführungszeichen (`<<'EOF'`).
  - **Davor:** Zeilenanfang oder `;`, `&&`, `||`, `|`, `(`, dann höchstens `if`, `then`, `do`, `!`,
    `command`, `env` und Ähnliches, vor `apply` nur `-C <pfad>`, `-c <name>=<wert>`, `--no-pager`, `-P`.
    `xargs git apply` sperrt, weil `xargs` Argumente anhängt. **Nicht abgedeckt** ist ein
    Unterbefehl, den `xargs` erst liefert und der vor `git` steht (`echo add x | xargs git`).

  Ein so freigegebener Aufruf läuft auch durch, wenn `add`, `commit` oder `stage` darin vorkommt
  (`--no-add`, `--exclude=add.md`). Steht in derselben Zeile ein `$` oder Backtick außerhalb
  einfacher Anführungszeichen, sperrt er weiter: Aufruf dann einzeln ausführen.

  Ein anderer git-Unterbefehl oder ein anderes Programm (`git pull && kubectl apply -f x.yaml`) zählt
  nicht. Nennt der Befehl `alias`, entfällt diese Unterscheidung.
- **Positivliste: gemessen wird nur die einfache Form.** Eine Zeile, die `git` und `add`
  (`stage` gilt gleich) oder `commit` nennt, muss vollständig aus einfachen Abschnitten bestehen (getrennt an `;`,
  `&&`, `||`, `|`, `&`, Zeilenumbruch):
  - **Einfacher git-Befehl:** `git [-C <pfad>] <unterbefehl> …`. Das Programmwort ist genau
    `git`: kein Pfad (`/usr/bin/git`), kein Quoting (`"git"`, `g"i"t`), kein Escape (`g\it`),
    keine andere Schreibung (`GIT` — macOS startet es trotzdem). Vor dem Unterbefehl ist nur
    `-C <pfad>` erlaubt; der Pfad unterliegt der Zeichen-Positivliste (nächster Punkt).
  - **Pfadwörter (Zeichen-Positivliste):** Pfade von `add`/`commit` und das Ziel von `-C`
    sind nur in zwei Formen zulässig, geprüft auf der Form, wie sie in der Zeile steht:
    - unquotiert nur aus `A-Z a-z 0-9 . _ / + @ , -` sowie den Globs `* ? [ ]`; Globs
      nur **hinter `--`** (`git add -- *.md`) und dann breit gemessen, **oder**
    - ganz in **einem** Paar einfacher Anführungszeichen, innen jedes druckbare ASCII-Zeichen
      außer `'` (wörtlich, auch `$`, Klammern, Backslash): `git add 'a=b.md'`,
      `git add 'notes#1.md'`, `git add 'a b.md'`, `git add 'a$b.md'`.

    Vor `--` erzeugt ein Glob womöglich Optionen: Liegt eine Datei namens `-f` im
    Verzeichnis, wird aus `git add * .env` ein `git add -f … .env`. Deshalb sperrt jedes Wort
    vor `--` mit unquotiertem `* ? [ ]` oder einem zsh-`extendedglob`-Zeichen `# ^ ~`, auch
    ein Datenwert (`git commit -m *`) und das Ziel von `-C`. Ein Pfad, der mit `:` beginnt
    (Pathspec-Magie wie `:/`), sperrt auch in Anführungszeichen.

    Alles andere sperrt, an jeder Stelle im Wort: `=`, `~`, `^`, `#`, `!`, `:`, `%`, `{`, `}`,
    `$`, Backslash, doppelte Anführungszeichen, Quote-Verkettungen (`""=x`, `a"b"`),
    Nicht-ASCII und Steuerzeichen. So muss der Guard nicht wissen, welche Expansion bash
    oder zsh an welcher Stelle anwendet (Inventar unten). Ein Beispiel für den Grund: zsh
    ersetzt `=name` (Option `EQUALS`, Standard an) durch einen Programmpfad, auch nach einer
    leeren Quote-Verkettung, aus `""=.env` wird mit `.` im PATH `./.env`.
  - **Expansion (für jedes Wort):** In jedem Wort einer `add`/`commit`-Zeile, also im
    Programmwort, in Optionen, Datenwerten, Pfaden und im `-C`-Ziel, stehen `$`, Backtick,
    Backslash und `!` **nur innerhalb einfacher Anführungszeichen**. Doppelte
    Anführungszeichen sind zulässig, wenn ihr Inhalt keines dieser Zeichen enthält. Damit
    gibt es keine Parameter-, Befehls- oder Arithmetikexpansion und kein `"$@"`, das zu
    mehreren Argumenten wird: Mit den Positionsparametern `x -a` wird aus
    `git commit -m "$@"` ein `git commit -m x -a`. Eine Ausnahme gibt es nicht, auch nicht
    für `-m "$(cat <<'EOF' … EOF )"` (seit Fixrunde 8, R-H1: Die frühere Ausnahme befreite
    das ganze zusammengesetzte Wort, `"$(cat …)""$@"` wurde zu `-m xx -a`). Ausweg für
    Nachrichten mit `$`: `git commit -m 'Preis $5'`; mehrzeilig über stdin, siehe unten.
  - **Übrige Argumente:** wörtlich, ohne Klammern und ohne `GIT_`. Eine Option ohne ihren
    Wert am Zeilenende (`git commit -m`) sperrt.
  - **Daten:** Die Werte von `commit -m/--message`, `-c/-C` und `--author` gelten als Daten,
    `git commit -m 'GIT_DIR=x'` und `git commit -m GIT_DIR=x -- datei` sperren nicht. Es gilt
    die Expansionsregel oben, dazu keine unquotierten Globs (siehe oben).
  - **Nachricht aus einem Here-Document (Positivliste):** Erlaubt ist genau
    `-F - <<'WORT'` (auch `--file=-`): Der Text erreicht git über stdin und wird nie zu
    Argumenten, auch nicht unter `zsh -f` (Probe: `"$@"` und `$(…)` im Text kommen wörtlich
    an, git sieht genau `commit -F -`). `-m "$(cat <<'WORT' … )"` sperrt. `WORT` besteht nur
    aus `A-Z` und `_`, steht in einfachen Anführungszeichen direkt hinter `<<`, danach folgt
    ein Leerzeichen, ein Tab oder das Zeilenende. Der Text endet an der **ersten** Zeile, die
    genau `WORT` ist. Alles andere sperrt: `<<'EOF'#x` (für die Shell ist `EOF#x` der
    Begrenzer, eine `git add`-Zeile dazwischen liefe), Kleinbuchstaben, Ziffern, `<<EOF`
    ohne Anführungszeichen (Text würde expandiert), `<< 'EOF'`, `<<-`, zusammengesetzte Quotes.
  - **Dateiinhalt in der Nachricht:** `-F`/`--file` nur mit `-` **und** nur mit einem
    Here-Document im selben Abschnitt; `git commit -F -` ohne Here-Document sperrt.
    `-t`/`--template` sperren. Sonst landete der Inhalt einer geschützten Datei in der
    Commit-Nachricht (`git commit -F .env`).
  - **Optionen:** `add` kennt `-f -u -A -v -n -N` und `--`; `commit` die üblichen
    Schalter (`-a -q -v -s -n -e -i -o -z`, `--amend`, `--no-edit`, `--allow-empty` …).
    Die vollständige Abgleichstabelle mit der Optionsliste von Git steht in
    [`OPTIONEN.md`](OPTIONEN.md). Interaktive Modi sperren (`commit --interactive`, `-p`/`--patch`,
    `add -i`/`-p`/`-e`), denn sie können Unverfolgtes stagen. Unbekannte Optionen,
    `--pathspec-from-file`, `-c key=wert`, `--git-dir`, `--work-tree`, `--namespace` und
    `--no-pager` sperren.
  - **Zeilen mit `add`/`commit`:** Sie bestehen nur aus `add`/`commit`-Abschnitten, verbunden
    mit `&&`, `;` oder Zeilenumbruch. Jeder andere Abschnitt in derselben Zeile sperrt, auch
    ein lesender (`git status`, `git log`, `true`, ein Filter), ebenso jedes `&`, `|` und `||`.
    Grund: Gemessen wird vor der ganzen Zeile, und ein lesender Befehl kann vorher schreiben
    (`git log --output=.env; git add .env`, `… | sort -o .env; git add .env`); bei `&` und `|`
    gibt es keine Reihenfolge. Ausweg: `git add`/`git commit` als eigenen Aufruf ohne
    vorgeschaltete Befehle ausführen.
  - **Zeilen ohne `add`/`commit`,** die `git` und das Wort `add`/`commit` nur als Argument
    nennen (`git log --grep commit`), lesen sich weiter mit den git-Befehlen `status`, `diff`,
    `log`, `show`, `rev-parse`, `ls-files`, `fetch`, `remote`, `branch`, `tag`, `describe`,
    `shortlog`, `push`, `pull`, `checkout`, `switch`, `merge`, `rebase`, `stash`, `restore`,
    `reset` und den Filtern `head`, `tail`, `grep`, `wc`, `cat`, `sort`, `uniq`, `cut` hinter
    einer Pipe. Sie messen nichts.
  - **Umleitungen und Kommentare:** Erlaubt sind `2>&1`, `>&2`, `1>&2` und nach `/dev/null`,
    jeweils an einem Befehl. Ein Abschnitt, der nur aus einer Umleitung besteht
    (`git add a.md; >/dev/null`), sperrt: Was die Shell daraus macht, hängt von ihr ab
    (zsh: `NULLCMD`).
    `#` am Wortanfang beginnt einen Kommentar, der überlesen wird. Mitten im Wort
    (`notes#1.md`) gehört `#` zum Wort; in einem Pfadwort sperrt es, denn zsh mit
    `EXTENDED_GLOB` liest es als Musterzeichen (`.e#nv` trifft `.env`). Ausweg: `'notes#1.md'`.
  - **Alles andere sperrt mit Exit 2** und nennt die einfache Form als Ausweg. Ebenso jede
    Zeile mit `add`/`commit`, die nicht einfach ist und `$` oder einen Backtick außerhalb
    einfacher Anführungszeichen, `$'…'`, `GIT_`, `eval`, `env -S`/`--split-string` oder eine
    Klammer enthält, auch ohne sichtbares `git`.
  - **Warum so streng:** Der Nutzer des Hooks ist ein Assistent, der umformulieren kann.
    Jede Erweiterung eines Shell-Parsers um weitere Schreibweisen hat bisher neue Lücken
    geöffnet. Die Positivliste begrenzt die zugelassenen Formen auf wenige; belegt ist sie
    durch die Proben in `hooks/tests/test-git-kontext.sh` und den Rot-Beweis, nicht durch
    einen Beweis, dass keine Umgehung mehr existiert.
- **Bewusste Kosten (Fehlalarme):**
  - Vorsätze und Ketten mit anderen Programmen: `cd sub && git add x` (Ausweg:
    `git -C sub add x`), `npm test && git commit -am x`, `X=1 git add x`, `env …`, `command …`,
    `sudo …`, `/usr/bin/git add`, `git --no-pager commit`.
  - Ketten mit lesenden Befehlen, Filtern oder `&`: `git status && git add x`,
    `git add x 2>&1 | tail -3`, `git add a & git add b`, `git add x && git push`.
    Ausweg: jeden Befehl als eigenen Aufruf.
  - Subshells und Blöcke: `(git add x)`, `{ git add x; }`.
  - `git update-index` in jeder Form, auch `--refresh`, `--chmod` und `--skip-worktree`. Ausweg
    für Rechte: `chmod +x x.sh`, dann `git add x.sh`.
  - `git apply` mit allem außerhalb seiner Positivliste, auch wenn es harmlos ist: `git apply "$p"`,
    `git apply "p.patch"`, `git apply *.patch`, `git apply ~/p.patch`, `-vq`,
    `--directory='{docs}'`. Ausweg: den Pfad wörtlich und ohne Quotes nennen, Optionen einzeln.
  - Text, der `git` und danach `apply` nennt, wenn auf `git` kein anderes Wort folgt
    (`echo "nutze git, apply …"`), und ein Befehl über 50.000 Bytes, der beides nennt.
  - Das Wort `stage` hinter `git` in einer nicht einfachen Zeile (`git checkout stage && npm test`).
    `git checkout stage` allein und `git ls-files --stage` laufen durch.
  - Text, der `git` und `add`/`commit` nur **nennt**: `echo 'bitte git add'`,
    `grep -rn "git add" .`, `gh pr create --body "… git commit …"`. Ausweg: Text in eine Datei
    schreiben (`--body-file`, `-F`).
  - `add`/`commit` zusammen mit `$` in einer nicht einfachen Zeile, auch ohne git
    (`echo "$x"; npm add y`).
  - Pfade mit Zeichen außerhalb der Zeichen-Positivliste, auch wenn sie in bash harmlos
    wären: `git add a=b.md`, `git add notes#1.md`, `git add "a.md"`, `git add :/`,
    `git -C "sub" add x`. Ausweg: den Pfad ganz in einfache Anführungszeichen setzen
    (`git add 'a=b.md'`); `:/` als `git add -A` schreiben.
  - Globs vor `--`: `git add *.md`, `git commit -m wip*`. Ausweg: `git add -- *.md`, die
    Nachricht quotieren.
  - Commit-Nachricht per `-m "$(cat <<'EOF' … EOF )"`, wie sie Assistenten oft schreiben
    (seit Fixrunde 8, Grenze mit Ausweg). Ausweg: `git commit -F - <<'EOF'` mit dem Text
    darunter und `EOF` als letzter Zeile; der Text kommt über stdin, nicht als Argument.
  - Here-Documents außerhalb der Form `-F - <<'WORT'` (`<<EOF`, `<<'eof'`, `<< 'EOF'`),
    Nachricht aus einer Datei (`-F datei`, `-t vorlage`) und interaktive Commits.
- **Reichweite des Git-Kontexts:** Wörtliche `-C` werden nacheinander aufgelöst,
  relative Ziele jeweils physisch vom vorherigen Verzeichnis aus (auch bei Symlinks und `..`),
  absolute Ziele unabhängig davon. Ein leeres `-C` lässt den Ort unverändert. Jeder
  `add`/`commit`-Abschnitt einer Zeile wird in seinem eigenen Kontext gemessen;
  Repo-Wurzel, Schutzmuster und Messungen stammen aus dem Zielrepo. Fehlende Ziele und Ziele
  ohne Arbeitsbaum blockieren mit Exit 2, Begründung und Ausweg (`git -C` mit einem
  vorhandenen, wörtlichen Verzeichnis als eigener Aufruf).
- **Expansionen ohne sichtbares `add`/`commit`** (`echo "$HOME"`, `x=$(git rev-parse HEAD)`)
  misst er breit mit `-A` im Repo aus `cwd`. Liegt `cwd` außerhalb eines Repos, blockt er
  deshalb auch solche Befehle mit Exit 2 und einer Begründung auf stderr. Ein `$` oder
  Backtick in einfachen Anführungszeichen zählt nicht als Expansion (`grep 'TODO$'`), es sei
  denn, die Zeile enthält `"` oder `\'`. Dort kann ein `'` selbst wörtlich sein
  (`echo "'"`), und ohne Parser ist nicht sicher, wo einfache Anführungszeichen beginnen;
  dann zählt jedes `$`. Ebenso bei einem Here-Document ohne quotierten Begrenzer: Dort expandiert
  die Shell auch in einfachen Anführungszeichen. Als quotiert gilt nur ein Begrenzer, der mit `'`,
  `"` oder `\` beginnt; jeder andere zählt als offen (`<<EOF`, `<<-EOF`, `<< -EOF`, `<<--EOF`, `<<1.x`).
- **Einfache Anführungszeichen über mehrere Zeilen.** Hinter der ersten Zeile mit einer ungeraden
  Zahl von `'` ist nicht sicher, was innerhalb und was außerhalb steht. Steht dahinter ein `$` oder
  Backtick zwischen zwei `'`, sperrt er mit Exit 2 („nicht sicher zerlegbar“), auch ohne geschützte
  Datei und auch, wenn schon eine andere Expansion sichtbar ist: Die breite Messung sieht ignorierte
  und erst später erzeugte Dateien nicht. Ausgenommen sind Zeilen mit `git add`/`git commit`, die
  vollständig zerlegt oder ohnehin gesperrt werden. Ausweg: die Befehle einzeln aufrufen. Ein
  mehrzeiliges `awk '…'` mit `$1` auf einer eigenen Zeile wird wie bisher breit gemessen, mehrzeiliger
  Text ohne `$` läuft durch.
- **Grenzen, nicht erkennbar:**
  - Variablen, die in einem **früheren** Befehl der Sitzung exportiert wurden (`GIT_DIR`,
    `GIT_WORK_TREE` …), und ein früheres `cd`.
  - Git-Aliase (`git ci -am x`) und Autokorrektur (`help.autocorrect`): Der Guard misst nur
    die Unterbefehle `add` und `commit`, so wie sie dastehen.
  - Ein Unterbefehl, der erst durch eine Expansion entsteht, ohne dass `add`/`commit` in der
    Zeile steht (`git $(printf 'a%sd' d) .env`): breit gemessen, aber nur im Repo aus `cwd` und
    ohne ignorierte Dateien. Käme so ein `-f` zustande, bliebe eine ignorierte `.env` unbemerkt.
  - Der Inhalt eines Patches wird nicht gelesen: `git apply p.patch` kann eine geschützte Datei im
    Arbeitsbaum anlegen. Gemessen wird sie beim nächsten `git add`.
  - Ein Unterbefehl, der erst durch einen Glob entsteht (`git sta?e .env` neben einer Datei namens
    `stage`) oder durch Klammern mitten im Wort (`git a{dd,} .env` neben einer Datei namens `a`):
    nicht erkannt.
  - Skripte, `make`, `source`/`.`, Shell-Funktionen und -Aliase, die selbst `git` aufrufen.
  - Globale zsh-Aliase (`alias -g X=.env`): Sie ersetzen jedes unquotierte Wort, auch ein
    Pfadwort, das die Zeichen-Positivliste passiert. Der Guard kennt die Aliase der Sitzung
    nicht. Einfache Anführungszeichen verhindern die Ersetzung.
  - Inhalte, die erst zur Laufzeit dekodiert werden (z. B. `base64 -d | sh`).
  - Sichtbar ist nur die eigene Befehlszeile, so wie sie im Werkzeug-Aufruf steht. Der
    Guard liest sie nach bash-Regeln; eine andere Shell kann einzelne Formen anders
    auslegen. Für Pfadwörter fängt die Zeichen-Positivliste das ab; das Inventar unten nennt
    je Expansionsart die Probe.
  - Repo-Konfiguration mit Nebenwirkung (z. B. `core.fsmonitor`) prüft der Guard nicht,
    ebenso wenig `commit.template` aus der Git-Konfiguration. Ausdrücklich: `commit -S`
    startet `gpg.program`, `commit --trailer` kann `trailer.<key>.cmd` ausführen; beide
    Optionen sind zugelassen, ihre konfigurierten Programme prüft der Guard nicht.
  - Ein Pfad, der zufällig aus `'`, Zeilenumbruch und `add '` zusammengesetzt ist, kann die
    zeilenweise Ausgabe von `git add --dry-run` mehrdeutig machen (es gibt dort kein `-z`).
    Der Guard verlangt deshalb streng `add '…'`/`remove '…'` je Zeile und dass jeder
    gemeldete Pfad existiert; ein Pfad mit Zeilenumbruch sperrt dadurch. Ein gezielt
    konstruierter Satz von Dateien, der beide Bedingungen erfüllt, ist nicht ausgeschlossen.
  - Git-Hooks, Filter (`clean`/`smudge`, `textconv`) und Editoren (`commit -e`,
    `core.editor`), die beim Befehl laufen und dabei Arbeitsbaum oder Index ändern, sieht der
    Guard nicht.
  - Änderungen zwischen Messung und Ausführung: Der Guard misst den Zustand vor dem Befehl;
    was ein anderer Prozess danach anlegt, gehört nicht zur Messung.
  - Groß-/Kleinschreibung und Unicode in Befehlen sind nur in den Locales der Testläufe
    belegt (lokal `de_DE.UTF-8`, CI mit der Vorgabe des Linux-Runners).
  - `git add -f` mit `.`, `-A` oder Glob misst breit einschließlich ignorierter Dateien; in
    großen Arbeitsbäumen dauert die Messung entsprechend länger.
- **Ohne `jq` blockt er.** Ohne geparste Kommandozeile prüft er nichts — und ein Guard, der auf einem
  frisch aufgesetzten Rechner unbemerkt abgeschaltet ist, ist gefährlicher als gar keiner, weil man
  ihm vertraut. Fail-closed ist hier die einzige vertretbare Richtung.
- **Leere oder unlesbare Eingabe sperrt er.** Ohne Eingabe oder bei JSON, das sich nicht lesen
  lässt (etwa abgeschnitten), gibt es kein Urteil, also Exit 2. Gültiges JSON ohne Befehl
  (`tool_input.command` fehlt oder ist leer) lässt er durch: Dann gibt es nichts zu prüfen.
- **Befehlslänge.** Befehle mit `git` und `add`/`commit` oder mit einer Expansion, die länger als
  50.000 Bytes sind, zerlegt er nicht, sondern sperrt sie mit dem Hinweis, den Befehl zu kürzen
  oder aufzuteilen. Gezählt wird das Befehlsfeld ohne Zeilenumbrüche am Ende; die entfallen beim
  Einlesen. Eine Commit-Nachricht gehört in ein Here-Document (`git commit -F - <<'EOF'`),
  längerer Text in eine Datei im Repo, die getrennt mit `git add` dazukommt. `git commit -F <datei>`
  sperrt der Guard selbst (Nachricht nur über stdin). Ein Here-Document mit rund 42.000 Bytes
  voller `$`, `"` und Backslash läuft durch (Testfall). Befehle ohne diese Merkmale lässt er wie
  bisher ohne Zerlegung durch, gleich welcher Länge. Alles vor der Grenze (Relevanzprüfung,
  Entfernen von Zeilenfortsetzungen) läuft in linearer Zeit: 300.000 Bytes mit 150.000
  Zeilenfortsetzungen sperrt er in 0,2 s.
- **Scheitert ein Werkzeug, sperrt er.** Bis zur Relevanzentscheidung arbeiten `tr`, `awk`, `sed`,
  `grep` und `wc`, dazu `jq` für das Arbeitsverzeichnis. Fehlt eines oder scheitert ein Aufruf
  (bei `grep` Exit 2 und höher, Exit 1 heißt kein Treffer), sperrt er mit Exit 2 und nennt das
  Werkzeug. Vorher war das Ergebnis dann leer, und leer hieß „nichts gefunden“: `git add .env`
  lief ohne `awk` mit Exit 0 durch. Die eigene Musterdatei liest er ohne `tr`, auch mit
  `--staged`: Scheiterte es dort, galten still die Vorgaben, und `kunden-*.csv` kam durch. Eine
  Musterdatei nur aus Kommentaren und Leerzeilen führt weiter zu den Vorgaben. Auch der Status
  von `cat`, das die Eingabe liest, zählt: Gab es nur einen gültigen Anfang ohne Befehl aus und
  scheiterte dann, galt die Eingabe als harmlos (Exit 0).
- **Zeichenprüfung unabhängig von der Spracheinstellung.** Ob ein Pfad nur erlaubte Zeichen
  enthält, prüft er mit `LC_ALL=C`, nur in dieser Prüfung: Dann ist jedes Byte ein Zeichen, und
  Bytes ab 0x80 sind nie erlaubt. Unter `ja_JP.SJIS` kam ein Nicht-ASCII-Pfad in einfachen
  Anführungszeichen vorher durch. Die Tests prüfen `C`, eine UTF-8-Spracheinstellung und
  `ja_JP.SJIS`; fehlt eine davon auf dem Rechner, steht der Fall als übersprungen da.
- **Schritt- und Abschnittsgrenze.** Unter der Längengrenze kostet nicht die Länge, sondern die
  Zahl der Zerlegungsschritte (jedes `$` oder `\"` in doppelten Anführungszeichen, jedes
  Globzeichen und jedes kurze Wort ist einer) und die Zahl der gemessenen Abschnitte (jeder
  startet git-Prozesse). Ein Befehl mit `git` und `add`/`commit`, der mehr als 6.000 Schritte
  braucht (etwa `git add` mit rund 3.000 Pfaden) oder mehr als 20 add/commit-Abschnitte hat,
  wird nicht geprüft, sondern gesperrt, mit dem Hinweis, ihn aufzuteilen.
- **Gemessene Laufzeit.** Unter macOS mit bash 3.2 braucht der Guard knapp unter der Längen-
  und der Schrittgrenze höchstens 1,7 s: langes Wort 0,7 s, viele Pfade 0,9 bis 1,5 s,
  Here-Document 0,4 s, 100 und 25.000 Zeilenfortsetzungen 0,6 s, viele `$` oder `\"` in
  doppelten Anführungszeichen 0,7 bis 0,9 s, viele Globzeichen 0,9 bis 1,4 s, viele einfach
  quotierte Pfade 1,0 bis 1,7 s. Die Werte stammen von einem Rechner; ein anderer kann
  langsamer sein, das Zeitlimit der Vorlagen ist 10 s.
- **Zeitlimit und Abbruch.** Die Vorlagen setzen `"timeout": 10` (Sekunden) und
  `"onFailure": "block"`. Ohne `onFailure` gilt bei beiden Assistenten: Scheitert der Hook
  (Zeitlimit, Start fehlgeschlagen, anderer Exitcode als 0 oder 2), läuft der Befehl weiter.
  - **Claude Code:** `onFailure` braucht v2.1.295 oder neuer. Die Hook-Dokumentation
    ([hooks](https://code.claude.com/docs/en/hooks.md)) sagt dazu: „On `PreToolUse`, a
    timed-out `command`, `http`, or `mcp_tool` hook doesn't block the tool call, except for
    hooks [whose failure blocks the action]“ und „Requires Claude Code v2.1.295 or later.“
    Ältere Versionen brechen nach dem Zeitlimit ab und führen den Befehl aus. Wie sie den
    unbekannten Schlüssel behandeln, ist nicht geprüft.
  - **Codex:** `onFailure` (`continue` oder `block`, Vorgabe `continue`) gibt es ab Codex
    0.173.0 ([openai/codex#62831](https://github.com/openai/codex/pull/62831)). Die
    Hook-Seite der Codex-Dokumentation nennt den Schlüssel nicht (geprüft am 21.12.2026). In
    älteren Versionen steht er nicht in der Handler-Struktur und wird nach dem Quelltext
    übergangen (`codex-rs/protocol/src/hooks.rs`, 0.172.0, ohne `deny_unknown_fields`); dort
    gilt `continue`. Das ist aus dem Quelltext abgeleitet, nicht in einem Lauf belegt.
  - Ohne `onFailure` schützt deshalb nur, dass der Guard schnell bleibt: Die Längengrenze hält
    die Zerlegung weit unter 10 s. Die Messung mit `git` dauert in großen Arbeitsbäumen
    länger (siehe oben); dort ist eine Version mit `onFailure` die eigentliche Sicherung.

## Expansionsinventar (Pfadwörter)

Je Expansionsart von bash und zsh mindestens eine Probe in einem `add`-Pfadwort
(`hooks/tests/test-git-kontext.sh`, Abschnitt „Expansionsinventar“). Quelle: Man-Page und
Abschnitt.

| Expansion | Quelle | Probe | Ergebnis |
|---|---|---|---|
| History `!` | zshexpn(1) HISTORY EXPANSION · bash(1) HISTORY EXPANSION | `git add !x` | sperrt |
| Alias, global | zshmisc(1) ALIASING · bash(1) ALIASES | `git add a.md` | **Grenze:** nicht erkennbar (siehe Grenzen) |
| Prozesssubstitution | zshexpn(1) PROCESS SUBSTITUTION · bash(1) Process Substitution | `git add <(cat a.md)`, `git add =(cat a.md)` | sperrt |
| Parameter | zshexpn(1) PARAMETER EXPANSION · bash(1) Parameter Expansion | `git add $x`, `git add ${x}` | sperrt |
| Kommando | zshexpn(1) COMMAND SUBSTITUTION · bash(1) Command Substitution | `git add $(echo a.md)`, Backticks | sperrt |
| Arithmetik | zshexpn(1) ARITHMETIC EXPANSION · bash(1) Arithmetic Expansion | `git add $((1)).md` | sperrt |
| Brace | zshexpn(1) BRACE EXPANSION · bash(1) Brace Expansion | `git add {a,b}.md`, `git add {1..3}.md` | sperrt |
| Tilde | zshexpn(1) FILENAME EXPANSION · bash(1) Tilde Expansion | `git add ~/a.md`, `git add ~+/a.md` | sperrt |
| `=` (EQUALS) | zshexpn(1) FILENAME EXPANSION | `git add =git`, `git add ''=git` | sperrt |
| Glob `* ? [ ]` | zshexpn(1) FILENAME GENERATION · bash(1) Pathname Expansion | `git add -- *.md` / `git add *.md` | hinter `--` zugelassen, breit gemessen; vor `--` sperrt |
| Glob-Qualifier | zshexpn(1) FILENAME GENERATION | `git add *(.)` | sperrt |
| `extendedglob` `^ ~ #` | zshexpn(1) FILENAME GENERATION | `git add ^a.md`, `a~b.md`, `a#.md` | sperrt |
| `extglob` / `KSH_GLOB` | bash(1) Pathname Expansion | `git add @(a).md` | sperrt |
| ANSI-C `$'…'` | bash(1) QUOTING | `git add $'a.md'` | sperrt |
| Locale `$"…"` | bash(1) QUOTING | `git add $"a.md"` | sperrt |

## Gemessen, nicht geschätzt

Bei den breiten Formen fragt der Guard `git add --dry-run`, was der Befehl **tatsächlich** stagen
würde — statt `git status` zu lesen und daraus zu schließen. `git status` weiß nichts darüber, ob
eine Datei vom Befehl überhaupt erfasst würde, und kennt die Wirkung von `.gitignore` in diesem
Zusammenhang nicht.

| Befehl | Was er anfasst | Womit gemessen |
|---|---|---|
| `git stage …` | wie `git add …` | wie `git add …` |
| `git add -A` · `.` · `--all` | auch Unverfolgtes | `git add -A --dry-run` |
| `git add -u` · `--update` | nur bereits Verfolgtes | `git add -u --dry-run` |
| `git commit -a` · `-am` | nur bereits Verfolgtes | `git add -u --dry-run` |
| `git add <pfad> …` · `git add -- <pfad>` | nur diese Pfade | `git add --dry-run -- <pfad> …` |
| `git -C <ziel> add <pfad> …` · `git -C <ziel> add .` | nur diese Pfade, relativ zu `<ziel>` | `git -C <ziel> add --dry-run -- <pfad> …` |
| `git commit <pfad> …` · `-i`/`-o <pfad>` | nur diese Pfade, nur Verfolgtes | `git add -u --dry-run -- <pfad> …` |
| `git add -f` mit `-A`, `.` oder Glob hinter `--` | auch Ignoriertes | `git add -A -f --dry-run` |
| `$` oder Backticks ohne `add`/`commit` in der Zeile | unbekannt | `git add -A --dry-run` im Repo aus `cwd` |
| `git update-index`, `git apply` mit `--cached`/`--index`/`-3` | unbekannt | keine Messung: Sperre |
| nicht einfache Zeile mit `git` und `add`/`commit` | — | keine Messung: Sperre (Positivliste) |

Ohne diese Unterscheidung kommt ein Fehlalarm garantiert: `git add -u` bei gleichzeitig
herumliegender, unverfolgter `.env` — und ebenso `git add notiz.md` neben derselben `.env`.

**Gezielt messen heißt nicht raten.** Wörtliche Pfade werden im aufgelösten Befehlsort
vermessen. Nach `-C` gilt auch `.` als gezielt messbar: `git -C sub add .` erfasst eine
`.env` im Stamm nicht. Globs führen zur breiten Messung, auch in einfachen Anführungszeichen
(`'*.md'` ist für git weiter ein Pathspec-Muster); Pathspec-Magie mit `:` und unbekannte
Add-Optionen sperren (Positivliste). Fehlt `cwd` oder ist
es kein absolutes vorhandenes Verzeichnis, blockiert ein prüfpflichtiger Befehl mit Exit 2.
`cwd` selbst darf außerhalb eines Repos liegen, wenn `-C` einen gültigen Arbeitsbaum bestimmt.

Die gezielte Messung erfasst auch `git add -f` auf eine ignorierte Datei. Ein **leeres**
Messergebnis bedeutet „nichts betroffen“. **Scheitert der Trockenlauf, sperrt der Guard**
mit „Messung gescheitert (Trockenlauf)“; einen Rückfall auf `git status` gibt es nicht mehr,
denn `status` zeigt ignorierte Dateien nicht, ein `add -f` bliebe dort unsichtbar. Bewusster
Fehlalarm: ein Tippfehler im Pfad (`git add fehlt.md`) sperrt; Ausweg: Pfad prüfen. Die
Ausgabe des Trockenlaufs liest der Guard streng (siehe Grenzen); im Modus `--staged` liest er
`git diff --cached` NUL-getrennt. Dort endet er mit Exit 0 nur, wenn Git eindeutig „not a
git repository“ meldet; jeder andere Fehler sperrt. Eine vorhandene, aber nicht lesbare
Musterdatei sperrt mit „Schutzmuster nicht lesbar“, statt still auf die Vorgaben
zurückzufallen. Was nicht gemessen ist, gilt nicht als harmlos.

Die separaten Kontexttests führen in ihren beiden Repos
kein echtes `git add` aus und prüfen nach jeder Probe, dass beide Indexe leer und keine
Indexdateien entstanden sind. Nur eine eigene Fixture ohne `.env` führt Befehle echt aus,
und zwar erst, nachdem der Guard sie freigegeben hat. So wird sichtbar, ob nach einem Exit 0
eine `.env` im Index liegt. Isoliert ist dabei die Git-Seite: Die Fixture läuft samt Guard
ohne globale und System-Konfiguration und ohne Vorlagen, also ohne Hooks. Eine Probe belegt
das (kein Hook, jede Konfigurationszeile stammt exakt aus `file:.git/config`) und meldet jeden
Abfrage- oder Listing-Fehler als Fehler; drei Gegenproben belegen, dass sie rot werden kann.
Die übrige Umgebung (PATH, HOME, Locale) erbt die Fixture. Scheitert ein freigegebener
Befehl, die Index-Abfrage oder ein Vorbereitungsschritt (`init`, `rm`, `touch`), zählt die
Probe als Fehler. Die Wirkungskontrolle prüft Index **und** HEAD (NUL-getrennt, jeder Pfad
mit Basisnamen `.env`): Nach einem erfolgreichen Commit ist der Diff leer, die Datei läge
dann nur noch in HEAD. Proben können der Shell Positionsparameter mitgeben, damit `"$@"` in
der echten Ausführung wirklich mehrere Argumente ergibt. Eine bewusste zsh-Abweichung im
Exitcode muss ihren Grund in stderr zeigen.

Freigegebene Befehle laufen zweimal: unter bash und, in einer Kopie der Fixture mit gleichem
Ausgangszustand, unter `zsh -f`. Proben, deren Gefahr nur unter bestimmten Bedingungen
besteht, stellen diese selbst her, etwa eine ausführbare, ignorierte `.env` und `.` im PATH
für `=`-Formen. Fehlt `zsh`, meldet die Suite „übersprungen“ mit der Zahl der nur unter bash
ausgeführten Befehle; die CI installiert `zsh` deshalb vorab.
