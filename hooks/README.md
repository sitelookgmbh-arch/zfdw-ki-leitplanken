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
| `pre-commit.vorlage` | git pre-commit | Derselbe Guard mit `--staged`: prüft den Index, greift bei jedem, der committet |
| `geschuetzte-pfade.vorlage` | — | Schutzmuster, projektspezifisch zu setzen |
| `tests/test-guard.sh` | — | 72 bestehende Fälle plus separate Kontextproben mit zwei Repos — inkl. gezieltem `git add`, `git -C <pfad>` (gemessen im Zielverzeichnis), Codex-Eingabeformat, `--staged` und der Verdrahtung beider Vorlagen aus einem Unterordner |
| `tests/test-verhaltensvergleich.py` | — | Exitcode-Vergleich mit `e983bd6`: ursprüngliche 72 Fälle und feste Shell-Beispiele; benötigt Python 3 und die Git-Historie |
| `tests/rot-beweis.sh` | — | Rot-Beweis: absichtlich kaputte Guards, die Suite muss jeden bemerken |

## Einbau

Werkzeug-Guard und pre-commit-Hook sind das **Standardpaar** — der eine ohne den anderen lässt
eine bekannte Lücke offen (siehe [Grenzen](#grenzen)):

```bash
mkdir -p .claude/hooks
cp hooks/guard-geschuetzte-daten.sh hooks/stop-git-status.sh .claude/hooks/
chmod +x .claude/hooks/*.sh
cp hooks/settings.json.vorlage .claude/settings.json
cp hooks/geschuetzte-pfade.vorlage .claude/geschuetzte-pfade
cp hooks/pre-commit.vorlage .git/hooks/pre-commit && chmod +x .git/hooks/pre-commit
```

**Die Vorlage ruft die Hooks über `"$CLAUDE_PROJECT_DIR"` auf, nicht über einen relativen Pfad.**
Claude Code startet einen Hook im aktuellen Arbeitsverzeichnis der Sitzung — nach einem `cd sub`
also in `sub/`. Ein relativer Pfad `.claude/hooks/…` wird dort nicht gefunden; der Hook endet mit
einem Fehler, und der ist nicht blockierend: Der Befehl läuft durch. Das ist fail-open, und zwar
still. `$CLAUDE_PROJECT_DIR` zeigt immer auf die Projektwurzel, in der die Sitzung begann. Die
Anführungszeichen gehören dazu, sonst bricht ein Pfad mit Leerzeichen. Die Codex-Vorlage löst
dasselbe über `$(git rev-parse --show-toplevel)`. Beide Verdrahtungen prüft
`tests/test-guard.sh` aus einem Unterordner heraus, mit Gegenprobe gegen den relativen Pfad.

Für Codex und für den pre-commit-Hook: siehe [Mit anderen Assistenten](../README.md#mit-anderen-assistenten).
Die Schutzmuster sucht der Guard in `.claude/geschuetzte-pfade`, `.codex/geschuetzte-pfade` oder
`.geschuetzte-pfade` — die erste gefundene gilt.

Dann die Schutzmuster auf das Projekt setzen — **das ist der Schritt, der zählt.** Die Vorgaben
decken Secrets ab, nicht deine Kundendaten.

Danach die Suite laufen lassen: `hooks/tests/test-guard.sh` — und nach Änderungen an der Suite selbst `hooks/tests/rot-beweis.sh`.
In diesem Repo laufen beide zusätzlich bei jedem PR und jedem Push auf `main` unter Linux
(`.github/workflows/tests.yml`).

## Warum es Tests gibt

Der Guard ist die Komponente, die im Ernstfall als einzige zwischen Fehler und Schaden steht — und
er löst im Alltag nie aus. Wenn er kaputtgeht, merkt es niemand. Nach jeder Änderung an den
Schutzmustern: Suite laufen lassen.

Die Suite enthält bewusst **Nicht-Treffer**. Ein Guard mit Fehlalarmen wird umgangen, und danach
schützt er gar nichts mehr.

## Grenzen

- **Er sieht nur, was über das Werkzeug des Assistenten läuft.** Ein `PreToolUse`-Hook prüft
  Befehle, die der Assistent über sein Shell-Werkzeug absetzt. Ein Mensch im Terminal, ein anderes
  Werkzeug, eine IDE-Integration oder ein Skript, das selbst `git` aufruft, laufen an ihm vorbei.
- **Er prüft das Hinzufügen, nicht das Hinausgehen.** `git push` von Dateien, die bereits verfolgt
  sind, Kopieren, Hochladen, Einfügen in ein Chatfenster, Netzwerkaufrufe: Datenabfluss außerhalb
  von `git add`/`git commit` deckt er nicht ab.
- **Er prüft den Befehl, nicht den Index.** Ein schlichtes `git commit -m …` über eine geschützte
  Datei, die bereits gestagt ist, lässt er durch (Exit 0) — der Befehl selbst fügt nichts hinzu.
  Diesen Fall fängt der pre-commit-Hook (`--staged`), der den Index prüft. Deshalb gehören beide
  zusammen.
- **Deshalb ist er eine Schicht, nicht die Sicherung.** Der pre-commit-Hook schließt einen Teil der
  Lücke, weil er bei jedem Commit greift, egal wer ihn auslöst — und ist wie jeder lokale Hook mit
  `git commit --no-verify` umgehbar. Was garantiert nicht ins entfernte Repo gelangen darf, braucht
  die Schicht darüber auf dem Server: Secret-Scanning mit Push-Schutz, ein Secret-Scanner in CI
  (z. B. gitleaks) als verpflichtender Statuscheck und Branch-Schutz, der ohne diese Prüfung nicht
  mergen lässt. Auch alle Schichten zusammen sind keine Sperre gegen jeden Datenabfluss: Was nicht
  über `git add`/`git commit` läuft, sehen sie nicht (siehe oben).
- Der Guard prüft, was ein Befehl **bewirken** würde — nicht, was jemand meint. Gegen eine falsche
  fachliche Entscheidung hilft er nicht.
- Er unterscheidet nicht, ob `git add` ein Befehl oder Teil eines Zitats ist. Liegt gleichzeitig eine
  geschützte Datei im Arbeitsbaum, blockt er auch dann. Bewusst so.
- **Reichweite des Git-Kontexts:** Wörtliche `-C` werden nacheinander aufgelöst,
  relative Ziele jeweils physisch vom vorherigen Verzeichnis aus (auch bei Symlinks und `..`),
  absolute Ziele unabhängig davon.
  Ein leeres `-C` lässt den Ort unverändert. Repo-Wurzel, Schutzmuster und Messungen stammen
  aus dem Zielrepo, auch wenn es ein anderes als das Repo aus `cwd` ist.
  `--git-dir` und `--work-tree` werden getrennt oder mit `=` unterstützt; relative Werte
  löst Git nach allen `-C` auf. Unbekannte globale Optionen neben Kontextoptionen (auch `-c`), fehlende Ziele,
  Ziele ohne Arbeitsbaum und nicht auflösbare Kontexte blockieren mit Exit 2 und Begründung.
  Wer `-c key=wert` zusammen mit `-C` braucht, wiederholt den Aufruf ohne `-c`.
- **Git mit Pfadpräfix und Vorsatz:** Als Git gilt jedes Programm namens `git`, auch mit
  absolutem oder relativem Pfad (`/usr/bin/git`, `./git`) und nach `command`, `exec` oder
  `env` (dort auch mit `VAR=wert`), auch in Anführungszeichen (`"/usr/bin/git"`, `'./git'`).
  Danach gilt dieselbe Kontextauflösung wie für `git`.
- **`GIT_*`-Variablen in derselben Zeile:** Bei `git add`/`git commit` sperrt der Guard mit Exit 2, ohne Werte aufzulösen, wenn eine Variable `GIT_*` den Zielkontext verlegen könnte:
  - **Einfacher Befehl:** Jede Zuweisung `GIT_*=…` vor dem **letzten** Wort, das ein Git-Programm ist, sperrt. Das gilt auch quotiert, zusammengesetzt (`"GIT_DI""R=…"`), nach `env`, `env -i`, `env -u git`, `command`, `sudo -u git` und mit `+=`. `env -S`/`--split-string` sperrt immer.
  - **Kette, Substitution, Zeilenfortsetzung oder sonst nicht zerlegbare Zeile:** Zusätzlich sperrt jede Zuweisung oder jeder Export eines `GIT_*`-Namens irgendwo in der Zeile (`export`, `declare -x`, `typeset -x`, `export GIT_DIR` ohne Wert). Geprüft wird auf der Zeile **und** auf einer entquoteten Kopie ohne `"`, `'` und `\`.
  - **Vorfilter:** Git wird auch direkt nach `(`, `{`, `!` oder einem Backtick erkannt, nach entfernten Zeilenfortsetzungen (`\` + Zeilenende) und in zusammengesetzter Schreibweise (`g"i"t`).
  - Erfasst wird jede Variable `GIT_*`, nicht nur `GIT_DIR`/`GIT_WORK_TREE`/`GIT_INDEX_FILE` & Co.
  - `GIT_DIR=… git status` und andere Unterbefehle bleiben erlaubt. Ein `$` in einfachen Anführungszeichen gilt nicht als Substitution.
  - **Verbleibende Fehlalarme (fail-closed, bewusst in Kauf genommen):**
    - `GIT_*=` in einer Commit-Nachricht, sobald die Zeile **kein einfacher Befehl** ist (Kette, Kommentar, Zeilenfortsetzung, `$`/Backtick außerhalb einfacher Quotes). In einem einfachen Befehl (`git commit -m '… GIT_DIR=x …'`) sperrt er nicht.
    - Kommentare (`git add README.md # GIT_DIR=x`).
    - Dateinamen mit `GIT_*=` in Ketten (`true && git commit -F 'GIT_DIR=x'`).
    - Ausweg: die Nachricht umformulieren oder den Befehl einzeln ausführen.
  - **Grenzen, nicht erkennbar:**
    - Variablen, die in einem **früheren** Befehl der Sitzung exportiert wurden.
    - Shell-Aliase, Funktionen und `eval`.
    - `source`/`.` eines Skripts.
    - `bash -c`/`sh -c` mit einer Zeichenkette.
    - `xargs`, Here-Strings und Here-Documents, die einen Befehl erst erzeugen.
    - Sichtbar ist nur die eigene Befehlszeile, so wie sie im Werkzeug-Aufruf steht.
  Optionen dieser Vorsätze (`env -i`, `command -p`) liest er nicht; solche Aufrufe misst er
  breit bzw. sperrt sie bei Kontextoptionen. Shell-Aliase, Funktionen und `eval` erkennt er
  nicht.
- **Expansionen werden nicht ausgewertet.** Sobald `$` oder Backticks im Befehl stehen,
  misst er breit mit `-A`, auch ohne wörtlich erkennbares `git add`. Das erfasst unquotierte
  Substitutionen mit Leerzeichen und variable Unterbefehle, kann aber auch harmlose Befehle
  oder wörtlich zitierte Dollarzeichen blockieren. Das Ziel einer dynamischen Verzeichniswahl
  außerhalb des Repos aus `cwd` kann diese Messung nicht bestimmen. Liegt `cwd` außerhalb
  eines Repos, blockt er deshalb auch Befehle ohne git wie `echo "$HOME"` mit Exit 2
  und einer Begründung auf stderr.
  Shell-Ausdrücke sowie `cd`-/`pushd`-Ketten werden weiterhin im Repo aus `cwd`
  gemessen; deren tatsächliches Ziel wird nicht aufgelöst. Enthält ein unlesbarer
  Befehl eine Kontextoption (`-C`, `--git-dir`, `--work-tree`) vor dem Unterbefehl
  eines Git-Aufrufs, blockiert er. Gleichnamige Optionen anderer Programme lösen
  diese Sperre nicht aus. Optionswerte wie `--namespace add` gelten dabei nicht als Unterbefehl.
- **Ohne `jq` blockt er.** Ohne geparste Kommandozeile prüft er nichts — und ein Guard, der auf einem
  frisch aufgesetzten Rechner unbemerkt abgeschaltet ist, ist schlimmer als keiner. Fail-closed ist
  hier die einzige vertretbare Richtung.

## Gemessen, nicht geschätzt

Bei den breiten Formen fragt der Guard `git add --dry-run`, was der Befehl **tatsächlich** stagen
würde — statt `git status` zu lesen und daraus zu schließen. `git status` weiß nichts darüber, ob
eine Datei vom Befehl überhaupt erfasst würde, und kennt die Wirkung von `.gitignore` in diesem
Zusammenhang nicht.

| Befehl | Was er anfasst | Womit gemessen |
|---|---|---|
| `git add -A` · `.` · `--all` · `:/` | auch Unverfolgtes | `git add -A --dry-run` |
| `git add -u` · `--update` | nur bereits Verfolgtes | `git add -u --dry-run` |
| `git commit -a` · `-am` | nur bereits Verfolgtes | `git add -u --dry-run` |
| `git add <pfad> …` · `git add -- <pfad>` | nur diese Pfade | `git add --dry-run -- <pfad> …` |
| `git -C <ziel> add <pfad> …` · `git -C <ziel> add .` | nur diese Pfade, relativ zu `<ziel>` | `git -C <ziel> add --dry-run -- <pfad> …` |
| `git commit <pfad> …` · `-i`/`-o <pfad>` | nur diese Pfade, nur Verfolgtes | `git add -u --dry-run -- <pfad> …` |
| `$` oder Backticks, mit oder ohne Anführungszeichen | unbekannt | `git add -A --dry-run` im Repo aus `cwd` |
| alles andere, was sich nicht sicher zerlegen lässt | unbekannt | wie oben breit: `-A` (bzw. `-u` bei `-u`/`commit`) |

Ohne diese Unterscheidung kommt ein Fehlalarm garantiert: `git add -u` bei gleichzeitig
herumliegender, unverfolgter `.env` — und ebenso `git add notiz.md` neben derselben `.env`.

**Gezielt messen heißt nicht raten.** Wörtliche Pfade werden im aufgelösten Befehlsort
vermessen. Nach `-C` gilt auch `.` als gezielt messbar: `git -C sub add .` erfasst eine
`.env` im Stamm nicht. Unbekannte Add-Optionen, Globs und Pathspec-Magie führen weiterhin
zur breiten Messung, soweit kein unsicherer Kontextwechsel vorliegt. Fehlt `cwd` oder ist
es kein absolutes vorhandenes Verzeichnis, blockiert ein prüfpflichtiger Befehl mit Exit 2.
`cwd` selbst darf außerhalb eines Repos liegen, wenn `-C` einen gültigen Arbeitsbaum bestimmt.

Die gezielte Messung erfasst auch `git add -f` auf eine ignorierte Datei. Ein **leeres**
Messergebnis bedeutet „nichts betroffen“; nur ein fehlgeschlagener Trockenlauf führt zur
Statusmessung im selben Zielkontext. Die separaten Kontexttests führen kein echtes `git add`
aus und prüfen nach jeder Probe, dass beide Indexe leer und keine Indexdateien entstanden sind.
