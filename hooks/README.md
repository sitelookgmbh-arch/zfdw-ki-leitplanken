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
| `tests/test-guard.sh` | — | 79 Fälle plus 114 Kontextproben mit zwei Repos (`tests/test-git-kontext.sh`) — inkl. gezieltem `git add`, `git -C <pfad>` (gemessen im Zielverzeichnis), Positivliste, Codex-Eingabeformat, `--staged` und der Verdrahtung beider Vorlagen aus einem Unterordner |
| `tests/test-verhaltensvergleich.py` | — | Exitcode-Vergleich mit `e983bd6`: ursprüngliche 72 Fälle und feste Shell-Beispiele; jede gewollte Abweichung ist nach Befehl, Fixture-Zustand und Anzahl begründet; benötigt Python 3 und die Git-Historie |
| `tests/rot-beweis.sh` | — | Rot-Beweis: 31 absichtlich kaputte Guards, die Suite muss jeden bemerken |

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
- **Positivliste: gemessen wird nur die einfache Form.** Eine Zeile, die `git` und `add`
  oder `commit` nennt, muss vollständig aus einfachen Abschnitten bestehen (getrennt an `;`,
  `&&`, `||`, `|`, `&`, Zeilenumbruch):
  - **Einfacher git-Befehl:** `git [-C <pfad>] <unterbefehl> …`. Das Programmwort ist genau
    `git`: kein Pfad (`/usr/bin/git`), kein Quoting (`"git"`, `g"i"t`), kein Escape (`g\it`),
    keine andere Schreibung (`GIT` — macOS startet es trotzdem). Vor dem Unterbefehl ist nur
    `-C <pfad>` erlaubt, wörtlich oder in Anführungszeichen ohne `$`.
  - **Argumente:** wörtlich, auch in Anführungszeichen, ohne `$`, Backtick, Backslash,
    Klammern, ohne `GIT_` und ohne unquotiertes `=` am Wortanfang: zsh ersetzt `=name`
    (Option `EQUALS`, Standard an) durch den Pfad des gleichnamigen Programms, aus `=.env`
    wird mit `.` im PATH `./.env`. `=` mitten im Wort (`a=b.md`) bleibt wörtlich, in der
    Commit-Nachricht (`-m =x`) ist es Daten. Unquotierte Globs (`*.md`) führen zur breiten Messung.
  - **Daten:** Die Werte von `commit -m/--message`, `-F/--file`, `-c/-C` und `--author`
    gelten als Daten und werden weder entquotet noch ausgewertet — `git commit -m "Preis $5;
    GIT_DIR=x"` und `git commit -m GIT_DIR=x -- datei` sperren nicht. Ausgenommen sind
    `$(…)`, `${…}` und Backticks in doppelten Anführungszeichen, denn die Shell führt sie aus.
    Erlaubt ist genau die Form `-m "$(cat <<'EOF' … EOF )"` mit quotiertem Begrenzer
    (der Text endet an der **ersten** Zeile `EOF`) und `-F - <<'EOF'`.
  - **Optionen:** `add` kennt `-f -u -A -v -n -N` und `--`; `commit` die üblichen
    Schalter (`-a -q -v -s -n -e -i -o -z -p`, `--amend`, `--no-edit`, `--allow-empty` …).
    Unbekannte Optionen, `--pathspec-from-file`, `-c key=wert`, `--git-dir`,
    `--work-tree`, `--namespace` und `--no-pager` sperren.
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
    (`notes#1.md`) gehört `#` zum Wort und führt zur breiten Messung wie ein Glob, denn zsh
    mit `EXTENDED_GLOB` liest es als Musterzeichen (`.e#nv` trifft `.env`).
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
  - Text, der `git` und `add`/`commit` nur **nennt**: `echo 'bitte git add'`,
    `grep -rn "git add" .`, `gh pr create --body "… git commit …"`. Ausweg: Text in eine Datei
    schreiben (`--body-file`, `-F`).
  - `add`/`commit` zusammen mit `$` in einer nicht einfachen Zeile, auch ohne git
    (`echo "$x"; npm add y`).
- **Reichweite des Git-Kontexts:** Wörtliche `-C` werden nacheinander aufgelöst,
  relative Ziele jeweils physisch vom vorherigen Verzeichnis aus (auch bei Symlinks und `..`),
  absolute Ziele unabhängig davon. Ein leeres `-C` lässt den Ort unverändert. Jeder
  `add`/`commit`-Abschnitt einer Zeile wird in seinem eigenen Kontext gemessen;
  Repo-Wurzel, Schutzmuster und Messungen stammen aus dem Zielrepo. Fehlende Ziele und Ziele
  ohne Arbeitsbaum blockieren mit Exit 2, Begründung und Ausweg (`git -C` mit einem
  vorhandenen, wörtlichen Verzeichnis als eigener Aufruf).
- **Expansionen ohne sichtbares `add`/`commit`** (`echo "$HOME"`, `x=$(git rev-parse HEAD)`)
  misst er breit mit `-A` im Repo aus `cwd`. Liegt `cwd` außerhalb eines Repos, blockt er
  deshalb auch solche Befehle mit Exit 2 und einer Begründung auf stderr.
- **Grenzen, nicht erkennbar:**
  - Variablen, die in einem **früheren** Befehl der Sitzung exportiert wurden (`GIT_DIR`,
    `GIT_WORK_TREE` …), und ein früheres `cd`.
  - Git-Aliase (`git ci -am x`) und Autokorrektur (`help.autocorrect`): Der Guard misst nur
    die Unterbefehle `add` und `commit`, so wie sie dastehen.
  - Ein Unterbefehl, der erst durch eine Expansion entsteht, ohne dass `add`/`commit` in der
    Zeile steht (`git $(printf 'a%sd' d) .env`): breit gemessen, aber nur im Repo aus `cwd`.
  - Skripte, `make`, `source`/`.`, Shell-Funktionen und -Aliase, die selbst `git` aufrufen.
  - Inhalte, die erst zur Laufzeit dekodiert werden (z. B. `base64 -d | sh`).
  - Sichtbar ist nur die eigene Befehlszeile, so wie sie im Werkzeug-Aufruf steht. Der
    Guard liest sie nach bash-Regeln; eine andere Shell kann einzelne Formen anders
    auslegen (bekannt und abgefangen: `#` mitten im Wort und `=` am Wortanfang unter zsh).
  - Repo-Konfiguration mit Nebenwirkung (z. B. `core.fsmonitor`) prüft der Guard nicht.
  - Groß-/Kleinschreibung und Unicode in Befehlen sind nur in den Locales der Testläufe
    belegt (lokal `de_DE.UTF-8`, CI mit der Vorgabe des Linux-Runners).
  - `git add -f` mit `.`, `-A` oder Glob misst breit einschließlich ignorierter Dateien; in
    großen Arbeitsbäumen dauert die Messung entsprechend länger.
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
| `git add -f` mit `-A`, `.` oder Glob | auch Ignoriertes | `git add -A -f --dry-run` |
| `$` oder Backticks ohne `add`/`commit` in der Zeile | unbekannt | `git add -A --dry-run` im Repo aus `cwd` |
| nicht einfache Zeile mit `git` und `add`/`commit` | — | keine Messung: Sperre (Positivliste) |

Ohne diese Unterscheidung kommt ein Fehlalarm garantiert: `git add -u` bei gleichzeitig
herumliegender, unverfolgter `.env` — und ebenso `git add notiz.md` neben derselben `.env`.

**Gezielt messen heißt nicht raten.** Wörtliche Pfade werden im aufgelösten Befehlsort
vermessen. Nach `-C` gilt auch `.` als gezielt messbar: `git -C sub add .` erfasst eine
`.env` im Stamm nicht. Globs, `#` mitten im Wort und Pathspec-Magie führen zur breiten Messung; unbekannte Add-Optionen
sperren (Positivliste). Fehlt `cwd` oder ist
es kein absolutes vorhandenes Verzeichnis, blockiert ein prüfpflichtiger Befehl mit Exit 2.
`cwd` selbst darf außerhalb eines Repos liegen, wenn `-C` einen gültigen Arbeitsbaum bestimmt.

Die gezielte Messung erfasst auch `git add -f` auf eine ignorierte Datei. Ein **leeres**
Messergebnis bedeutet „nichts betroffen“; nur ein fehlgeschlagener Trockenlauf führt zur
Statusmessung im selben Zielkontext. Die separaten Kontexttests führen in ihren beiden Repos
kein echtes `git add` aus und prüfen nach jeder Probe, dass beide Indexe leer und keine
Indexdateien entstanden sind. Nur eine eigene Fixture ohne `.env` führt Befehle echt aus,
und zwar erst, nachdem der Guard sie freigegeben hat. So wird sichtbar, ob nach einem Exit 0
eine `.env` im Index liegt. Diese Fixture läuft samt Guard ohne globale und System-Konfiguration
und ohne Vorlagen (belegt: keine Hooks, nur lokale Konfiguration). Scheitert ein freigegebener
Befehl oder die Index-Abfrage, zählt die Probe als Fehler.
