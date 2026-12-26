#!/usr/bin/env bash
# Testsuite fuer guard-geschuetzte-daten.sh
#
# Enthaelt bewusst BEIDE Sorten Faelle: Treffer (muss blocken) und
# Nicht-Treffer (darf nicht blocken). Ein Guard mit Fehlalarmen wird umgangen
# und schuetzt danach gar nichts mehr.
#
# Aufruf:  hooks/tests/test-guard.sh

set -uo pipefail
VORLAGEN="$(cd "$(dirname "$0")/.." && pwd)"
GUARD="${GUARD:-$VORLAGEN/guard-geschuetzte-daten.sh}"
ok=0; fehl=0

arbeitsplatz=$(mktemp -d)
trap 'rm -rf "$arbeitsplatz"' EXIT
cd "$arbeitsplatz" || exit 1
git init -q .
git config user.email t@example.invalid
git config user.name Test
echo "inhalt" > harmlos.md
mkdir -p src && echo "code" > src/app.ts

pruefe() { # name  erwarteter_code  befehl
  local name="$1" erwartet="$2" befehl="$3" code
  jq -n --arg cwd "$PWD" --arg command "$befehl" \
    '{cwd: $cwd, tool_name: "Bash", tool_input: {command: $command}}' \
    | "$GUARD" >/dev/null 2>&1
  code=$?
  if [ "$code" -eq "$erwartet" ]; then
    printf '  ok    %-46s (Code %s)\n' "$name" "$code"; ok=$((ok+1))
  else
    printf '  FEHL  %-46s (Code %s, erwartet %s)\n' "$name" "$code" "$erwartet"; fehl=$((fehl+1))
  fi
}

echo "Nicht-Treffer (duerfen NICHT blocken):"
pruefe "kein git-Befehl"                    0 "ls -la"
pruefe "git status"                         0 "git status"
pruefe "git commit -m 'x'"                  0 "git commit -m 'add feature'"
pruefe "git add einer harmlosen Datei"      0 "git add harmlos.md"
pruefe "Bulk-Add ohne geschuetzte Datei"    0 "git add -A"

echo
echo "Treffer (muessen blocken):"
echo "GEHEIM=1" > .env
pruefe ".env vorhanden, Bulk-Add -A"        2 "git add -A"
pruefe ".env vorhanden, git add ."          2 "git add ."
pruefe ".env direkt benannt"                2 "git add .env"
pruefe "Add in Befehlskette"                2 "npm run build && git add -A"
rm -f .env

mkdir -p shared/data && echo "kunde" > shared/data/echt.json
pruefe "shared/data/ per Bulk-Add"          2 "git add -A"
rm -rf shared

echo "-----BEGIN KEY-----" > deploy.pem
pruefe "Schluesseldatei"                    2 "git add -A"
rm -f deploy.pem

echo "begriff" > .herkunft-begriffe-infrastruktur
pruefe "zweite Begriffsliste (Infrastruktur)" 2 "git add -A"
rm -f .herkunft-begriffe-infrastruktur

echo
echo "Bekannte Ueberdeckung (bewusst so):"
# Positivliste: Eine Zeile, die git und add/commit nennt, aber kein einfacher
# git-Befehl ist, sperrt immer — auch ohne geschuetzte Datei im Arbeitsbaum.
pruefe "'git add' im Zitat blockt ebenfalls" 2 "echo 'bitte git add nicht vergessen'"
pruefe "\$ in einfachen Quotes, kein git add"  0 "grep -rn 'TODO\$' --exclude-dir=.git ."
pruefe "add mit \$ in einfachen Quotes"         0 "grep -c 'add\$' harmlos.md"
pruefe "git mit Expansion, ohne add/commit"     0 'x=$(git rev-parse HEAD)'

echo
echo "Eigene Musterdatei:"
mkdir -p .claude && printf '# eigene Muster\nkunden-*.csv\n' > .claude/geschuetzte-pfade
echo "a,b" > kunden-liste.csv
pruefe "eigenes Muster greift"              2 "git add -A"
rm -f kunden-liste.csv
echo "GEHEIM=1" > .env
pruefe "Vorgaben inaktiv bei eigener Datei" 0 "git add -A"
# Nur Kommentare und Leerzeilen: keine eigenen Muster, also gelten die Vorgaben.
printf '# nur Kommentare\n\n   \n# noch einer\n' > .claude/geschuetzte-pfade
pruefe "Musterdatei nur Kommentare: Vorgaben"   2 "git add -A"
rm -f .env .claude/geschuetzte-pfade

echo
echo "Gemessen statt geschaetzt:"
# Ein geschuetzter Pfad ist bereits verfolgt und wurde geaendert.
mkdir -p shared/data && echo '{"a":1}' > shared/data/echt.json
git add -f shared/data/echt.json harmlos.md >/dev/null 2>&1
git commit -qm fixture >/dev/null 2>&1
echo '{"a":2}' > shared/data/echt.json
pruefe "commit -am stagt verfolgte Datei"    2 "git commit -am 'wip'"
pruefe "commit ohne -a stagt nichts"         0 "git commit -m 'wip'"
pruefe "commit mit Pfad stagt diese Datei"    2 "git commit -m 'wip' shared/data/echt.json"
pruefe "commit -i -- Pfad"                   2 "git commit -i -m wip -- shared/data/echt.json"
pruefe "commit mit harmlosem Pfad"           0 "git commit -m 'wip' harmlos.md"
pruefe "git -C . commit -am"                 2 "git -C . commit -am 'wip'"
git checkout -- shared/data/echt.json 2>/dev/null

# `git add -u` fasst Unverfolgtes nicht an — `git status` haette es gemeldet.
echo "GEHEIM=1" > .env
pruefe "add -u ignoriert unverfolgte .env"   0 "git add -u"
pruefe "add -A erfasst dieselbe .env"        2 "git add -A"
rm -f .env
git rm -q --cached shared/data/echt.json >/dev/null 2>&1
rm -rf shared

echo
echo "Gezieltes git add — gemessen wird, was DIESER Befehl erfasst:"
# Eine unverfolgte .env liegt herum. Ein git add, das sie nicht nennt und nicht
# breit stagt, darf nicht blocken — sonst wird der Guard abgeschaltet.
echo "GEHEIM=1" > .env
mkdir -p docs sub && echo "notiz" > docs/notiz.md && echo "x" > sub/x.md
pruefe "add harmlos.md, .env liegt daneben"   0 "git add harmlos.md"
pruefe "add Pfad im Unterordner"              0 "git add docs/notiz.md"
pruefe "add -- harmlos.md"                    0 "git add -- harmlos.md"
pruefe ".env direkt benannt (gezielt)"        2 "git add .env"
pruefe "git add . mit .env"                   2 "git add ."
pruefe "git add -A mit .env"                  2 "git add -A"
pruefe "harmlos und .env zusammen"            2 "git add harmlos.md .env"
pruefe "Glob: breit gemessen"                  2 "git add *.md"
pruefe "Pfad per Kommandosubstitution: breit"       2 'git add "$(echo .env)"'
pruefe "Kette: unlesbar, breit"                2 "git add harmlos.md && git add .env"
pruefe "Pfad fehlt: Rueckfall breit"           2 "git add harmlos.md fehlt.md"
# Arbeitsverzeichnis aus dem Feld cwd (Claude Code und Codex liefern es mit).
mit_ort() { # name  erwarteter_code  ort  befehl
  local code meldung
  printf '{"cwd":"%s","tool_input":{"command":"%s"}}' "$3" "$4" | "$GUARD" >/dev/null 2>"$arbeitsplatz/stderr"; code=$?
  meldung=$(cat "$arbeitsplatz/stderr")
  if [ "$code" -eq "$2" ] && { [ "$2" -ne 2 ] || [[ "$meldung" == *"${5:-BLOCKIERT}"* ]]; }; then printf '  ok    %-46s (Code %s)\n' "$1" "$code"; ok=$((ok+1))
  else printf '  FEHL  %-46s (Code %s, erwartet %s; stderr: %s)\n' "$1" "$code" "$2" "$meldung"; fehl=$((fehl+1)); fi
}
mit_ort "cwd Unterordner, add notiz.md"       0 "$arbeitsplatz/docs" "git add notiz.md"
mit_ort "cwd Unterordner, add ../.env"        2 "$arbeitsplatz/docs" "git add ../.env"
echo
echo "Globale git-Optionen vor add (git -C):"
pruefe "git -C . add -A mit .env"             2 "git -C . add -A"
# git -C <pfad> mit woertlichen Argumenten: gemessen wird im Zielverzeichnis.
# Die .env im Stamm liegt ausserhalb von sub/ — git -C sub add . erfasst sie nicht.
pruefe "git -C sub add . , .env nur im Stamm"  0 "git -C sub add ."
pruefe "git -C sub add x.md, .env im Stamm"   0 "git -C sub add x.md"
mit_ort "cwd docs, git -C ../sub add ."       0 "$arbeitsplatz/docs" "git -C ../sub add ."
pruefe "git -C sub add ../.env"               2 "git -C sub add ../.env"
echo "GEHEIM=1" > sub/.env
pruefe "git -C sub add . , .env in sub/"      2 "git -C sub add ."
pruefe "git -C Substitution unquotiert"        2 'git -C $(echo sub) add .'
pruefe "git -C Backticks unquotiert"           2 'git -C `echo sub` add .'
pruefe "git -C Backticks quotiert"             2 'git -C "`echo sub`" add .'
pruefe "git -C Variable unquotiert"            2 'git -C $ZIEL add .'
pruefe "Variable als Unterbefehl"              2 'git $AKTION .'
pruefe "Substitution vor git"                 2 '$(echo git) add .'
pruefe "Substitution mit add -u bleibt breit"  2 'git -C $(echo sub) add -u'
rm -f sub/.env
# Unsichere Formen bleiben breit gemessen (fail-closed).
pruefe "git -C per Variable: breit"           2 'git -C "$ZIEL" add .'
pruefe "git -C per Substitution: breit"       2 'git -C "$(echo sub)" add .'
pruefe "git -C in Kette: breit"               2 "true && git -C sub add ."
pruefe "mehrere -C: breit"                    2 "git -C sub -C .. add ."
pruefe "git -C ohne Verzeichnis: breit"       2 "git -C fehlt add ."
rm -f .env
# Ignorierte .env: breites add laesst sie liegen, add -f nimmt sie trotzdem.
echo ".env" > .gitignore && echo "GEHEIM=1" > .env
pruefe "add -f auf ignorierte .env"           2 "git add -f .env"
pruefe "add -f . erfasst ignorierte .env"      2 "git add -f ."
pruefe "add -fA erfasst ignorierte .env"       2 "git add -fA"
pruefe "add . laesst ignorierte .env liegen"   0 "git add ."
pruefe "add .gitignore neben ignorierter .env" 0 "git add .gitignore"
rm -f .env .gitignore
rm -rf docs sub

echo
echo "Messung im cwd statt im Hook-Prozessverzeichnis:"
mkdir -p fremd
git init -q fremd
echo "GEHEIM=1" > fremd/.env
hook_ort=$(mktemp -d)
ohne_repo=$(mktemp -d)
git init -q "$hook_ort"
cd "$hook_ort" || exit 1
mit_ort "anderes Repo im cwd, Bulk-Add" 2 "$arbeitsplatz/fremd" "git add -A"
mit_ort "cwd ohne Repo blockt" 2 "$ohne_repo" "git add -A"
mit_ort "cwd fehlt blockt" 2 "" "git add -A"
mit_ort "cwd existiert nicht blockt" 2 "$arbeitsplatz/fehlt" "git add -A"
mit_ort "cwd relativ blockt" 2 "fremd" "git add -A"
mit_ort "Dollarzeichen ohne git, cwd ohne Repo" 2 "$ohne_repo" 'echo $HOME'
mit_ort "Backticks ohne git, cwd ohne Repo" 2 "$ohne_repo" 'echo `pwd`'
# Verzeichniswechsel deterministisch scheitern lassen, auch mit Root-Rechten.
printf 'cd() { return 1; }\n' > "$arbeitsplatz/cd-fehler.sh"
BASH_ENV="$arbeitsplatz/cd-fehler.sh" mit_ort "cd scheitert mit Blockgrund" 2 "$arbeitsplatz" 'git add -A' 'Wechsel nach cwd gescheitert'
rm -f "$arbeitsplatz/cd-fehler.sh"
cd "$arbeitsplatz" || exit 1
rm -rf "$hook_ort" "$ohne_repo" fremd

echo
echo "Codex-Eingabeformat:"
# Codex liefert mehr Felder, aber dasselbe tool_input.command.
echo "GEHEIM=1" > .env
printf '{"session_id":"s","cwd":"%s","hook_event_name":"PreToolUse","tool_name":"Bash","tool_use_id":"t","tool_input":{"command":"git add -A"},"model":"m"}' "$arbeitsplatz" \
  | "$GUARD" >/dev/null 2>&1; code=$?
if [ "$code" -eq 2 ]; then printf '  ok    %-46s (Code 2)\n' "Codex-Format, Bulk-Add mit .env"; ok=$((ok+1))
else printf '  FEHL  %-46s (Code %s, erwartet 2)\n' "Codex-Format, Bulk-Add mit .env" "$code"; fehl=$((fehl+1)); fi
rm -f .env

echo
echo "Modus --staged (git pre-commit):"
staged() { # name  erwarteter_code
  local code; "$GUARD" --staged </dev/null >/dev/null 2>&1; code=$?
  if [ "$code" -eq "$2" ]; then printf '  ok    %-46s (Code %s)\n' "$1" "$code"; ok=$((ok+1))
  else printf '  FEHL  %-46s (Code %s, erwartet %s)\n' "$1" "$code" "$2"; fehl=$((fehl+1)); fi
}
echo "neu" > harmlos2.md && git add harmlos2.md
staged "harmlose Datei gestagt"                0
echo "GEHEIM=1" > .env && git add -f .env
staged ".env gestagt"                          2
git restore --staged .env 2>/dev/null || git rm -q --cached .env; rm -f .env
mkdir -p shared/data && echo '{"a":1}' > shared/data/echt.json
git add -f shared/data/echt.json && git commit -qm fixture2 >/dev/null 2>&1
echo '{"a":2}' > shared/data/echt.json && git add -f shared/data/echt.json
staged "geaenderte geschuetzte Datei gestagt"  2
git reset -q HEAD~1 2>/dev/null; git rm -rq --cached shared harmlos2.md >/dev/null 2>&1; rm -rf shared harmlos2.md
mkdir -p .codex && printf 'kunden-*.csv\n' > .codex/geschuetzte-pfade
echo "a,b" > kunden-x.csv && git add kunden-x.csv
staged "Musterdatei unter .codex/"             2
git rm -q --cached kunden-x.csv; rm -rf kunden-x.csv .codex

echo
echo "Verdrahtung aus den Vorlagen, Aufruf aus einem Unterordner:"
# Claude Code und Codex starten Hooks im Arbeitsverzeichnis der Sitzung, nicht
# in der Repo-Wurzel. Ein relativer Hook-Pfad wird dort nicht gefunden, und ein
# nicht gefundener Hook blockt nicht (fail-open). Geprueft wird der Befehl genau
# so, wie er in der Vorlage steht, ausgefuehrt per `sh -c`.
mkdir -p .claude/hooks .codex/hooks sub
cp "$GUARD" .claude/hooks/guard-geschuetzte-daten.sh
cp "$GUARD" .codex/hooks/guard-geschuetzte-daten.sh
cp "$VORLAGEN/stop-git-status.sh" .claude/hooks/stop-git-status.sh
chmod +x .claude/hooks/*.sh .codex/hooks/*.sh
echo "GEHEIM=1" > .env
verdrahtet() { # name  erwarteter_code  vorlage  jq-pfad
  local befehl code ausgabe
  befehl=$(jq -er "$4" "$VORLAGEN/$3" 2>/dev/null) || befehl=""
  if [ -z "$befehl" ]; then
    printf '  FEHL  %-46s (kein Befehl in %s)\n' "$1" "$3"; fehl=$((fehl+1)); return
  fi
  ausgabe=$(cd "$arbeitsplatz/sub" && printf '{"cwd":"%s","tool_input":{"command":"git add -A"}}' "$arbeitsplatz/sub" \
      | CLAUDE_PROJECT_DIR="$arbeitsplatz" sh -c "$befehl" 2>&1); code=$?
  # Exit 0 allein beweist nicht, dass ein Skript lief: Beide Hooks geben hier etwas aus.
  [ -z "$ausgabe" ] && code=99
  if [ "$code" -eq "$2" ]; then printf '  ok    %-46s (Code %s)\n' "$1" "$code"; ok=$((ok+1))
  else printf '  FEHL  %-46s (Code %s, erwartet %s)\n' "$1" "$code" "$2"; fehl=$((fehl+1)); fi
}
verdrahtet "Claude-Vorlage: Guard blockt aus sub/"   2 settings.json.vorlage '.hooks.PreToolUse[0].hooks[0].command'
verdrahtet "Claude-Vorlage: Stop-Hook laeuft aus sub/" 0 settings.json.vorlage '.hooks.Stop[0].hooks[0].command'
verdrahtet "Codex-Vorlage: Guard blockt aus sub/"    2 codex-hooks.json.vorlage '.hooks.PreToolUse[0].hooks[0].command'
# Gegenprobe: Der alte relative Pfad wird aus sub/ nicht gefunden (127, kein Block).
# Ohne diese Probe bewiese ein Gruen oben nicht, dass der Unterordner etwas aendert.
( cd "$arbeitsplatz/sub" && printf '{"tool_input":{"command":"git add -A"}}' \
    | sh -c ".claude/hooks/guard-geschuetzte-daten.sh" >/dev/null 2>&1 ); code=$?
if [ "$code" -eq 127 ]; then printf '  ok    %-46s (Code %s)\n' "Gegenprobe: relativer Pfad aus sub/ fehlt" "$code"; ok=$((ok+1))
else printf '  FEHL  %-46s (Code %s, erwartet 127)\n' "Gegenprobe: relativer Pfad aus sub/ fehlt" "$code"; fehl=$((fehl+1)); fi
rm -rf .env .claude .codex sub

echo
echo "Einfache Anfuehrungszeichen, die keine sind:"
# Ein ' in doppelten Anfuehrungszeichen oder hinter einem Backslash ist woertlich. Wer von
# dort bis zum naechsten ' streicht, verdeckt die Expansion dazwischen.
echo "GEHEIM=1" > .env
pruefe "' in doppelten Quotes verdeckt nichts"  2 "echo \"'\" && git \$(printf \"a%sd\" d) .env && echo \"'\""
pruefe "\\' hinter Backslash verdeckt nichts"   2 "echo \\' && git \$(printf a%sd d) .env && echo \\'"
rm -f .env
# Gegenprobe: dieselbe Mischung ohne geschuetzte Datei laesst der Guard durch.
pruefe "\" und '\$' gemischt, nichts geschuetzt"   0 "grep -c \"x\" 'TODO\$' harmlos.md"

echo
echo "Weitere Befehle, die den Index fuellen:"
# git stage ist git add. update-index und apply --cached/--index/-3 lassen sich nicht messen
# und sperren immer. Inventar und Grenzen: hooks/README.md.
# Noch ohne .env: Sonst sperrte auch die breite Messung, und der Fall belegte die Regel nicht.
pruefe "apply --exclude=add.md neben Variable" 2 "git apply --exclude=add.md p.patch; echo \"\$x\""
echo "GEHEIM=1" > .env
printf 'diff --git a/neu.md b/neu.md\nnew file mode 100644\n--- /dev/null\n+++ b/neu.md\n@@ -0,0 +1 @@\n+x\n' > p.patch
pruefe "git stage: Datei benannt"              2 "git stage .env"
pruefe "git stage -A"                          2 "git stage -A"
pruefe "git stage ."                           2 "git stage ."
pruefe "git stage in Quotes zerlegt"           2 "git st\"ag\"e .env"
pruefe "git stage harmlos, .env daneben"       0 "git stage harmlos.md"
pruefe "update-index --add"                    2 "git update-index --add .env"
pruefe "Patch per Pipe an apply --cached"      2 "git diff --no-index /dev/null .env | git apply --cached"
pruefe "apply nur im Arbeitsbaum"              0 "git apply p.patch"
pruefe "apply --check -p1"                     0 "git apply --check -p1 p.patch"
pruefe "kubectl apply -f neben git"            0 "git status; kubectl apply -f stufe3.yaml"
# Positivliste der apply-Argumente: woertlich bekannte Teile laufen durch, alles andere sperrt.
pruefe "apply -p3"                             0 "git apply -p3 p.patch"
pruefe "apply -C3"                             0 "git apply -C3 p.patch"
pruefe "apply --check -p3"                     0 "git apply --check -p3 p.patch"
pruefe "apply mit Langoptionen und --"         0 "git -C . apply --whitespace=fix --directory=docs/neu -R -- a/p.patch"
pruefe "apply von stdin, Umleitungen"          0 "git apply - <p.patch >log 2>&1 && git apply p.patch &>log"
pruefe "apply in if und Subshell"              0 "if git apply --check p.patch; then (git apply p.patch); fi"
pruefe "apply mit Patch im Here-Document"      0 "git apply <<'EOF'"$'\n'"diff --git a/a.md b/a.md"$'\n'"EOF"
pruefe "anderes apply hinter git-Befehlen"     0 "cd . && git log -3 && terraform apply -auto-approve"
pruefe "apply als Suchwort und im Pfad"        0 "git log --grep apply -- docs/apply.md; git -C . diff docs/apply.md"
# add, commit und stage in einem freigegebenen apply-Aufruf sind keine Befehle (.env liegt daneben).
pruefe "apply --no-add"                        0 "git apply --no-add p.patch"
pruefe "apply --no-add hinter anderen Optionen" 0 "git apply --reject --allow-overlap --no-add p.patch"
pruefe "apply --exclude=add.md"                0 "git apply --exclude=add.md p.patch"
pruefe "apply --include=add.md"                0 "git apply --include=add.md p.patch"
pruefe "apply mit commit und stage im Pfad"    0 "git apply --exclude=commit.md docs/stage.patch && ls"
pruefe "apply --exclude=add.md --cached"       2 "git apply --exclude=add.md --cached p.patch"
pruefe "apply --no-add, danach git add .env"   2 "git apply --no-add p.patch; git add .env"
pruefe "apply --no-add, danach hub add"        2 "git apply --no-add p.patch; hub add .env"
# Neben dem freigegebenen Aufruf zaehlt jeder Befehl fuer den Index weiter, gleich hinter welchem Trenner.
fa="git apply --no-add p.patch"
pruefe "frei && git add"                       2 "$fa && git add .env"
pruefe "frei || git add"                       2 "$fa || git add .env"
pruefe "frei & git add"                        2 "$fa & git add .env"
pruefe "frei | git add"                        2 "$fa | git add .env"
pruefe "frei, Umbruch, git add -f"             2 "$fa"$'\n'"git add -f .env"
pruefe "frei in Subshell mit git add -f"       2 "($fa; git add -f .env)"
pruefe "frei && git commit -am"                2 "$fa && git commit -am x"
pruefe "frei && git stage -f"                  2 "$fa && git stage -f .env"
pruefe "frei && git update-index --add"        2 "$fa && git update-index --add .env"
pruefe "frei && git apply --cached"            2 "$fa && git apply --cached q.patch"
pruefe "frei, Kommentar, Umbruch, git add -f"  2 "$fa # kommentar"$'\n'"git add -f .env"
pruefe "frei;git add -f ohne Leerzeichen"      2 "git apply --exclude=add.md p.patch;git add -f .env"
pruefe "frei&&git add -f ohne Leerzeichen"     2 "$fa&&git add -f .env"
pruefe "frei >log; git add -f"                 2 "$fa >log; git add -f .env"
pruefe "frei in { } mit git add -f"            2 "{ $fa; git add -f .env; }"
pruefe "frei mit git add -f in \$( )"          2 "$fa \$(git add -f .env)"
pruefe "frei mit git add -f in Backticks"      2 "$fa \`git add -f .env\`"
pruefe "apply mit Pfad in Quotes"              2 'git apply "p.patch"'
pruefe "apply mit Glob als Pfad"               2 "git apply *.patch"
pruefe "apply, zsh-Glob in Klammern"           2 "git apply p.patch (--cached)"
# Zweite Pruefung: Ein Programm, das git umhuellt, mit einer Indexoption (hub apply --3way).
pruefe "Huelle: hub apply --3way"              2 "git status; hub apply --3way p.patch"
pruefe "Huelle: hub apply -q3"                 2 "git status; hub apply -q3 p.patch"
pruefe "Huelle: hub apply --ca"                2 "git status; hub apply --ca p.patch"
pruefe "ls-files --stage vor fremdem Filter"   0 "git ls-files --stage | awk '{print \$4}'"
pruefe "Branch namens stage"                   0 "git checkout stage"
pruefe "stage ohne git"                        0 "npm run deploy -- stage"
rm -f p.patch

echo
echo "Sperre mit belegter Git-Wirkung:"
# wirkung NAME LAGE BEFEHL [leer] — Der Guard muss mit 2 sperren, UND derselbe Befehl muss den Inhalt
# der geschuetzten Datei wirklich in den Index bringen (git ls-files --stage, Blob-Hash). Ohne
# diese Kontrolle bliebe ein Fall gruen, dessen Befehl nie etwas bewirkt haette. Zwischen Guard
# und Befehl muss der Index unveraendert sein (sonst haette der Guard selbst gestagt), und der
# Befehl muss mit 0 enden. leer: Erwartet wird ein Eintrag ohne Inhalt (git apply -N).
# LAGE: patch = p.patch legt .env an, die Datei selbst fehlt; verfolgt = .env mit altem Inhalt
# im Index, im Arbeitsbaum geaendert; neu = .env unverfolgt, daneben eine Datei namens stage;
# ignoriert = .env steht in .gitignore; glob = wie patch, dazu leere Dateien namens --cached,
# --index und -3; neben = .env unverfolgt, p.patch legt nur neu.md an; nichts = leeres Repo.
# Jeder Fall laeuft unter bash und zsh -f. GUARD_WIRKUNG_SHELLS legt die Shells fest (CI: "bash
# zsh"), dann ist eine fehlende Shell ein Fehler; ohne Vorgabe wird ein fehlendes zsh gemeldet.
if [ -n "${GUARD_WIRKUNG_SHELLS:-}" ]; then
  wirkung_shells="$GUARD_WIRKUNG_SHELLS"
  for s in $wirkung_shells; do
    command -v "$s" >/dev/null || { echo "  FEHL  Shell $s fehlt, Wirkungsfaelle nicht pruefbar"; fehl=$((fehl+1)); }
  done
elif command -v zsh >/dev/null; then wirkung_shells="bash zsh"
else wirkung_shells="bash"; echo "  uebersprungen: zsh fehlt, Wirkungsfaelle nur unter bash"
fi
wirkung_ok=""
wirkung() { local s; for s in $wirkung_shells; do wirkung_in "$s" "$@"; done; }
# wirkung_zsh — Formen, die nur zsh auswertet.
wirkung_zsh() { case " $wirkung_shells " in *" zsh "*) wirkung_in zsh "$@" ;; esac; }
ausfuehren() { # shell befehl
  case "$1" in
    zsh) zsh -f -c "$2" ;;
    *) "$1" -c "$2" ;;
  esac
}
wirkung_in() {
  local shell="$1" name="$2" lage="$3" befehl="$4" leer="${5:-}" ort code soll grund=""
  ort=$(mktemp -d "$arbeitsplatz/wirkung.XXXXXX")
  (
    unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
    export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
    cd "$ort" && git init -q . || exit 9
    case "$lage" in
      patch | glob)
        [ "$lage" = patch ] || : | tee ./--cached ./--index ./-3 >/dev/null
        printf 'diff --git a/.env b/.env\nnew file mode 100644\n--- /dev/null\n+++ b/.env\n@@ -0,0 +1 @@\n+GEHEIM=1\n' > p.patch ;;
      verfolgt) echo "ALT=1" > .env; git add -f .env; echo "GEHEIM=1" > .env ;;
      neu) echo "GEHEIM=1" > .env; echo x > stage ;;
      ignoriert) echo "GEHEIM=1" > .env; echo ".env" > .gitignore ;;
      neben)
        echo "GEHEIM=1" > .env
        printf 'diff --git a/neu.md b/neu.md\nnew file mode 100644\n--- /dev/null\n+++ b/neu.md\n@@ -0,0 +1 @@\n+x\n' > p.patch ;;
      nichts) ;;
      *) exit 9 ;;
    esac
    if [ "$leer" = leer ]; then soll=$(git hash-object --stdin </dev/null)
    else soll=$(echo "GEHEIM=1" | git hash-object --stdin); fi
    git ls-files --stage -- .env > vorher.txt
    git ls-files --stage > gesamt.txt
    grep -q "$soll" vorher.txt && exit 8
    [ "$lage" != verfolgt ] || [ -s vorher.txt ] || exit 7
    jq -n --arg cwd "$PWD" --arg command "$befehl" '{cwd: $cwd, tool_name: "Bash", tool_input: {command: $command}}' \
      | "$GUARD" >/dev/null 2>&1; [ $? -eq 2 ] || exit 6
    git ls-files --stage | cmp -s - gesamt.txt || exit 4
    ausfuehren "$shell" "$befehl" >/dev/null 2>&1 || exit 3
    git ls-files --stage -- .env | grep -q "$soll" || exit 5
  ); code=$?
  rm -rf "$ort"
  case "$code" in
    0) printf '  ok    %-46s (Code 2, Index belegt, %s)\n' "$name" "$shell"; ok=$((ok+1))
       wirkung_ok="$wirkung_ok $shell"; return ;;
    3) grund="Befehl selbst scheiterte" ;;
    4) grund="Index schon nach dem Guard veraendert" ;;
    5) grund="Befehl brachte .env nicht in den Index" ;;
    6) grund="Guard sperrte nicht mit 2" ;;
    7) grund=".env war vorher nicht im Index" ;;
    8) grund="Inhalt war schon vorher im Index" ;;
    *) grund="Aufbau gescheitert, Code $code" ;;
  esac
  printf '  FEHL  %-46s (%s, %s)\n' "$name" "$grund" "$shell"; fehl=$((fehl+1))
}
wirkung "update-index ohne --add (verfolgt)"    verfolgt "git update-index .env"
wirkung "apply --cached"                        patch    "git apply --cached p.patch"
wirkung "apply --index hinter dem Patch"        patch    "git apply p.patch --index"
wirkung "apply --ca (kuerzeste Form)"           patch    "git apply --ca p.patch"
wirkung "apply --ind (kuerzeste Form)"          patch    "git apply --ind p.patch"
wirkung "apply -3"                              patch    "git apply -3 p.patch"
wirkung "apply -3q"                             patch    "git apply -3q p.patch"
wirkung "apply -q3"                             patch    "git apply -q3 p.patch"
wirkung "apply -vq3"                            patch    "git apply -vq3 p.patch"
wirkung "apply -Rq3 rueckwaerts"                patch    "sed -i.bak -e 's/^new file/deleted file/' -e 's/^+GEHEIM/-GEHEIM/' -e 's/^@@.*/@@ -1 +0,0 @@/' -e 's,^--- .*,--- a/.env,' -e 's,^+++ .*,+++ /dev/null,' p.patch; git apply -Rq3 p.patch"
wirkung "apply mit Klammererweiterung"          patch    "git apply --{cached,cached} p.patch"
wirkung "git -c vor apply -q3"                  patch    "git -c color.ui=false apply -q3 p.patch"
wirkung "git -C . vor apply -q3"                patch    "git -C . apply -q3 p.patch"
wirkung "command git apply -q3"                 patch    "command git apply -q3 p.patch"
wirkung "env git apply -q3"                     patch    "env git apply -q3 p.patch"
wirkung "apply --3way"                          patch    "git apply --3way p.patch"
wirkung "apply -N (leerer Eintrag)"             patch    "git apply -N p.patch" leer
wirkung "apply -vN (leerer Eintrag)"            patch    "git apply -vN p.patch" leer
wirkung "apply --c?ched (Datei --cached)"       glob     "git apply --c?ched p.patch"
wirkung "apply --i* (Datei --index)"            glob     "git apply --i* p.patch"
wirkung "apply -? (Datei -3)"                   glob     "git apply -? p.patch"
wirkung_zsh "apply --(c|x)ached, zsh-Glob"       glob     "git apply --(c|x)ached p.patch"
wirkung "apply mit Option aus Variable"         patch    'x=--cached; git apply $x p.patch'
wirkung "apply &>log --cached"                  patch    "git apply p.patch &>log --cached"
wirkung "xargs haengt --cached an apply"        patch    "echo --cached | xargs git apply p.patch"
wirkung "Alias fuer apply, Option aus Glob"     glob     "git -c alias.a=apply a --c?ched p.patch"
wirkung "frei && git add, Wirkung"              neben    "$fa && git add .env"
wirkung "frei, Umbruch, git add, Wirkung"       neben    "$fa"$'\n'"git add .env"
hd_text="'\$(x=ad; git \${x}d .env)'"
wirkung "Here-Document <<EOF"                   neu      "cat <<EOF"$'\n'"$hd_text"$'\n'"EOF"
wirkung "Here-Document << -EOF"                 neu      "cat << -EOF"$'\n'"$hd_text"$'\n'"-EOF"
wirkung "Here-Document <<--EOF"                 neu      "cat <<--EOF"$'\n'"$hd_text"$'\n'"-EOF"
wirkung "Here-Document << -"                    neu      "cat << -"$'\n'"$hd_text"$'\n'"-"
wirkung "Here-Document <<- EOF"                 neu      "cat <<- EOF"$'\n'"$hd_text"$'\n'"EOF"
wirkung "Here-Document <<1.x"                   neu      "cat <<1.x"$'\n'"$hd_text"$'\n'"1.x"
wirkung "Here-Document, Begrenzer nach Umbruch" neu      "cat <<\\"$'\n'"EOF"$'\n'"$hd_text"$'\n'"EOF"
wirkung "Here-Document <<.EOF"                  neu      "cat <<.EOF"$'\n'"$hd_text"$'\n'".EOF"
wirkung "Here-Document <<:"                     neu      "cat <<:"$'\n'"$hd_text"$'\n'":"
# Die breite Messung sieht .env hier nicht (ignoriert, erst erzeugt); es sperrt allein die Regel
# zu mehrzeiligen Quotes. Eine schon erkannte Expansion darf sie nicht abschalten.
hd_f="'"$'\n'"'\$(x=ad; git \${x}d -f .env)'"$'\n'"'"
hd_neu="'"$'\n'"'\$(echo GEHEIM=1 >.env; x=ad; git \${x}d .env)'"$'\n'"'"
wirkung "mehrzeilige Quotes in << -EOF, add -f" ignoriert "cat << -EOF"$'\n'"$hd_f"$'\n'"-EOF"
wirkung "mehrzeilige Quotes neben \$, add -f"    ignoriert "echo \"\$HOME\"; cat <<EOF"$'\n'"$hd_f"$'\n'"EOF"
wirkung "mehrzeilige Quotes, .env erst erzeugt" nichts    "cat << -EOF"$'\n'"$hd_neu"$'\n'"-EOF"
wirkung "nur Backticks zwischen Quotes"         neu      "echo 'a"$'\n'"' \`git sta?e .env\` '"$'\n'"b'"
for s in $wirkung_shells; do
  echo "  Wirkungsfaelle belegt unter $s: $(printf '%s\n' $wirkung_ok | grep -cx "$s")"
done

echo
echo "Einfache Anfuehrungszeichen ueber mehrere Zeilen:"
# sed streicht je Zeile; beginnt eine Zeile innerhalb von '…', verdeckte das Streichen die
# Expansion zwischen zwei Paaren. .env liegt noch da.
pruefe "Expansion zwischen mehrzeiligen Quotes"  2 "echo 'a"$'\n'"' \$(x=ad; git \${x}d .env) '"$'\n'"b'"
pruefe "Backticks zwischen mehrzeiligen Quotes"  2 "echo 'a"$'\n'"' \`x=ad; git \${x}d .env\` '"$'\n'"b'"
pruefe "Here-Document ohne Quotes expandiert"    2 "cat <<EOF"$'\n'"'\$(x=ad; git \${x}d .env)'"$'\n'"EOF"
pruefe "Kommentar endet auf Backslash"           2 "echo a # ' \\"$'\n'"echo \$(x=ad; git \${x}d .env) # '"
pruefe "mehrzeilige Quotes ohne \$"               0 "python3 -c '"$'\n'"print(1)"$'\n'"'"
pruefe "\$ in Quotes vor mehrzeiligen Quotes"     0 "grep 'TODO\$' harmlos.md; echo 'a"$'\n'"b'"
pruefe "Here-Document mit Quotes, \$ in Quotes"   0 "cat <<'EOF'"$'\n'"awk '{print \$1}' harmlos.md"$'\n'"EOF"
pruefe "Here-Document <<- mit Quotes"          0 "cat <<-'EOF'"$'\n'"awk '{print \$1}' harmlos.md"$'\n'"EOF"
pruefe "Here-Document mit \\-Quotierung"        0 "cat << \\EOF"$'\n'"awk '{print \$1}' harmlos.md"$'\n'"EOF"
pruefe "Commit-Text mit Apostroph und \$"         0 "git commit -F - <<'EOF'"$'\n'"it's"$'\n'"kostet '\$5'"$'\n'"EOF"
rm -f .env
pruefe "mehrzeiliges awk mit \$, nichts geschuetzt" 0 "awk '"$'\n'"{ print \$1 }"$'\n'"' harmlos.md"
pruefe "\$ in mehrzeiligen Quotes und danach"     0 "awk '"$'\n'"{ print \$1 }"$'\n'"' harmlos.md; grep 'x\$' harmlos.md"

echo
echo "Schutzmuster mit Leerzeichen:"
mkdir -p .claude "kunden daten" && echo "a,b" > "kunden daten/a.csv"
printf '  kunden daten/*  \t# Kommentar\r\n' > .claude/geschuetzte-pfade
pruefe "Muster mit Leerzeichen, Bulk-Add"      2 "git add -A"
pruefe "Muster mit Leerzeichen, benannt"       2 "git add 'kunden daten/a.csv'"
printf ' \t*.csv \r\n \t \n' > .claude/geschuetzte-pfade
pruefe "Leerraum am Rand und CR entfallen"     2 "git add -A"
rm -rf .claude/geschuetzte-pfade "kunden daten"

echo
echo "Pfad mit Zeilenumbruch:"
# In \$(…) geht ein Zeilenumbruch am Ende verloren; gemessen wuerde sub statt sub<LF>.
mkdir -p sub "sub"$'\n' && echo "GEHEIM=1" > "sub"$'\n'/.env
pruefe "-C-Pfad mit Zeilenumbruch am Ende"     2 "git -C 'sub"$'\n'"' add ."
rm -rf sub "sub"$'\n'

echo
echo "Nicht-ASCII und Steuerzeichen in einfachen Quotes:"
# Die Dateien existieren und sind harmlos: Ohne die Zeichenpruefung wuerde gemessen und
# durchgelassen. Erlaubt ist in einfachen Quotes nur druckbares ASCII.
printf 'x\n' > "grüße.md"; printf 'x\n' > "a"$'\t'"b.md"
pruefe "Nicht-ASCII in einfachen Quotes"       2 "git add 'grüße.md'"
pruefe "Tabulator in einfachen Quotes"         2 "git add 'a"$'\t'"b.md'"
pruefe "druckbares ASCII in einfachen Quotes"  0 "git add 'harmlos.md'"
rm -f "grüße.md" "a"$'\t'"b.md"

echo
echo "Eingabe, Laenge und Laufzeit:"
# pruefe_roh NAME CODE MELDUNG EINGABE — rohe Eingabe; MELDUNG (leer = egal) muss auf stderr stehen.
pruefe_roh() {
  local name="$1" erwartet="$2" meldung="$3" code
  printf '%s' "$4" | "$GUARD" >/dev/null 2>"$arbeitsplatz/roh.err"; code=$?
  if [ "$code" -eq "$erwartet" ] && { [ -z "$meldung" ] || grep -q "$meldung" "$arbeitsplatz/roh.err"; }; then
    printf '  ok    %-46s (Code %s)\n' "$name" "$code"; ok=$((ok+1))
  else
    printf '  FEHL  %-46s (Code %s, erwartet %s %s)\n' "$name" "$code" "$erwartet" "$meldung"; fehl=$((fehl+1))
  fi
}
pruefe_roh "leere Eingabe"                     2 "leere Eingabe" ""
pruefe_roh "nur Leerraum"                      2 "leere Eingabe" $' \n\t '
pruefe_roh "abgeschnittenes JSON, git add"     2 "kein lesbares JSON" '{"tool_input":{"command":"git add harmlos.md"'
pruefe_roh "abgeschnittenes JSON, harmlos"     2 "kein lesbares JSON" '{"tool_input":{"command":"ls"'
pruefe_roh "kein JSON"                         2 "kein lesbares JSON" 'git add harmlos.md'
pruefe_roh "gueltiges JSON ohne Befehl"        0 "" '{"tool_name":"Read","tool_input":{"file_path":"x"}}'
pruefe_roh "gueltiges JSON, Befehl leer"       0 "" '{"tool_input":{"command":""}}'
# Abschnittsgrenze: Jeder add/commit-Abschnitt startet git-Prozesse; mehr als 20 sperren.
abschnitte() { local i s="git add harmlos.md"; for ((i = 1; i < $1; i++)); do s="$s && git add harmlos.md"; done; printf '%s' "$s"; }
pruefe "20 add-Abschnitte in einer Zeile"      0 "$(abschnitte 20)"
pruefe_roh "21 add-Abschnitte in einer Zeile"  2 "Abschnitten" \
  "$(jq -n --arg cwd "$PWD" --arg command "$(abschnitte 21)" '{cwd: $cwd, tool_name: "Bash", tool_input: {command: $command}}')"

# Lange Faelle (Grenze, Laufzeit): einige Sekunden je Lauf. Der Rot-Beweis schaltet sie mit
# GUARD_LANGE_FAELLE=0 ab, ausser fuer die Mutanten, die sie belegen; sonst liefe jede seiner
# Mutanten mit ihnen und der CI-Job ueberschritte sein Zeitlimit. Vorgabe: an.
if [ "${GUARD_LANGE_FAELLE:-1}" = 1 ]; then
# pruefe_lang NAME CODE MELDUNG BEFEHL — wie pruefe, aber mit Laufzeitschranke: Der Guard
# muss in 10 s fertig sein, dem Zeitlimit der Vorlagen (perl alarm, macOS und Linux).
pruefe_lang() {
  local name="$1" erwartet="$2" meldung="$3" code
  # Befehl ueber stdin, nicht per --arg: Linux begrenzt ein einzelnes Argument auf 128 KiB.
  printf '%s' "$4" | jq -Rs --arg cwd "$PWD" '{cwd: $cwd, tool_name: "Bash", tool_input: {command: .}}' \
    > "$arbeitsplatz/lang.json" || { printf '  FEHL  %-46s (JSON nicht gebaut)\n' "$1"; fehl=$((fehl+1)); return; }
  perl -e 'alarm shift; exec @ARGV' 10 "$GUARD" <"$arbeitsplatz/lang.json" >/dev/null 2>"$arbeitsplatz/lang.err"; code=$?
  if [ "$code" -eq "$erwartet" ] && { [ -z "$meldung" ] || grep -q "$meldung" "$arbeitsplatz/lang.err"; }; then
    printf '  ok    %-46s (Code %s, %s Bytes)\n' "$name" "$code" "$(printf '%s' "$4" | wc -c | tr -d ' ')"; ok=$((ok+1))
  else
    printf '  FEHL  %-46s (Code %s, erwartet %s %s; 142 = Zeitlimit)\n' "$name" "$code" "$erwartet" "$meldung"; fehl=$((fehl+1))
  fi
}
# Viele Pfade knapp unter der Grenze: die teuerste Form fuer die Zerlegung.
mkdir -p ablage
pfade="git add"; i=0
while [ ${#pfade} -lt 49900 ]; do
  d=$(printf 'ablage/datei-%05d.txt' "$i"); : > "$d"; pfade="$pfade $d"; i=$((i+1))
done
pruefe_lang "viele Pfade unter der Grenze, harmlos"   0 "" "$pfade"
echo "GEHEIM=1" > .env
pruefe_lang "viele Pfade unter der Grenze, mit .env"  2 "" "$pfade .env"
# Langes Wort und viele Woerter in der Commit-Nachricht.
wort=$(printf '%*s' 49900 '' | tr ' ' 'w')
pruefe_lang "langes Wort unter der Grenze, harmlos"   0 "" "git add harmlos.md && git commit -m \"$wort\""
pruefe_lang "langes Wort unter der Grenze, Bulk-Add"  2 "" "git add -A && git commit -m \"$wort\""
woerter=$(printf '%*s' 9980 '' | sed 's/ /Wort /g')
pruefe_lang "viele Woerter unter der Grenze, harmlos" 0 "" "git add harmlos.md && git commit -m \"$woerter\""
pruefe_lang "ueber der Grenze, harmlos"               2 "laenger als 50000" "git add harmlos.md && git commit -m \"${wort}wwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwww\""
pruefe_lang "weit ueber der Grenze, Bulk-Add"         2 "laenger als 50000" "git add -A && git commit -m \"$wort$wort$wort\""
pruefe_lang "ueber der Grenze ohne git: unveraendert" 0 "" "echo $wort$wort"
# Zeilenfortsetzungen (Fixrunde 1 zu #45): Die Relevanzpruefung entfernt sie vor der
# Laengengrenze. Die alte Ersetzung brauchte dafuer quadratisch Zeit.
fort=$(perl -e 'print "\\\n" x 24950; print "x"')
fort100=$(perl -e 'print(("a" x 480) . "\\\n") for 1..100; print "x"')
fortlang=$(perl -e 'print "\\\n" x 150000; print "x"')
pruefe_lang "viele Zeilenfortsetzungen, harmlos"      0 "" "git add harmlos.md && git commit -m '$fort'"
pruefe_lang "viele Zeilenfortsetzungen, mit .env"     2 "" "git add .env && git commit -m '$fort'"
pruefe_lang "100 Zeilenfortsetzungen, harmlos"        0 "" "git add harmlos.md && git commit -m '$fort100'"
# git ... apply neben sehr viel Text: Die Zerlegung der apply-Aufrufe darf nicht ins Zeitlimit laufen.
trenner=$(printf '%*s' 60000 '' | sed 's/ /a;b(c)/g')
pruefe_lang "apply neben 360.000 Bytes, Trennzeichen" 2 "laenger als 50000" "git x; apply $trenner"
pruefe_lang "apply unter der Grenze, Trennzeichen"  2 "" "git apply --cached p; ${trenner:0:49000}"
pruefe_lang "Fortsetzungen weit ueber der Grenze"     2 "laenger als 50000" "git add harmlos.md && git commit -m '$fortlang'"
# Schrittgrenze: Jedes $ in doppelten Anfuehrungszeichen ist ein eigener Zerlegungsschritt.
dollar=$(perl -e 'print "\$" x 49000')
pruefe_lang "viele \$ in doppelten Anfuehrungszeichen" 2 "Zerlegungsschritte" "git add harmlos.md && git commit -m \"$dollar\""
# Knapp unter der Schrittgrenze (2 Schritte je Wort): gemessen, nicht gesperrt.
quotiert=$(perl -e 'print " " . chr(39) . "harmlos.md" . chr(39) for 1..2900')
pruefe_lang "viele einfach quotierte Pfade, harmlos"  0 "" "git add --$quotiert"
# Fensterprobe: Die Zerlegung liest ein Fenster und laedt nach. Mit einem Fenster von 3
# Zeichen liegt jede Grenze mitten in Woertern, Anfuehrungszeichen und Here-Documents; die
# Entscheidung muss dieselbe bleiben. Die Kopie entsteht aus dem gepruefen Guard (auch aus
# einer Mutante im Rot-Beweis).
rm -rf .env ablage
klein="$arbeitsplatz/guard-kleines-fenster.sh"
sed -e 's/^FENSTER=[0-9]*$/FENSTER=3/' -e 's/^FENSTER_MIN=[0-9]*$/FENSTER_MIN=16/' "$GUARD" > "$klein"
chmod +x "$klein"
if [ "$(grep -cE '^FENSTER(=3|_MIN=16)$' "$klein")" -ne 2 ]; then
  printf '  FEHL  %-46s\n' "Fensterprobe: Fenstergroesse nicht gefunden"; fehl=$((fehl+1))
fi
echo "inhalt" > ablage-mit-langem-namen-fuer-die-fensterprobe.md
echo "GEHEIM=1" > zugang-mit-langem-namen-fuer-die-probe.env
fenster() { # NAME CODE BEFEHL — gegen den Guard und gegen die Kopie mit kleinem Fenster
  local g="$GUARD"
  pruefe "$1" "$2" "$3"
  GUARD="$klein"; pruefe "$1 (Fenster 3)" "$2" "$3"; GUARD="$g"
}
fenster "Pfad in einfachen Anfuehrungszeichen"  0 "git add 'ablage-mit-langem-namen-fuer-die-fensterprobe.md'"
fenster "geschuetzter Pfad, einfach quotiert"  2 "git add 'zugang-mit-langem-namen-fuer-die-probe.env'"
fenster "langer unquotierter Pfad"             0 "git add ablage-mit-langem-namen-fuer-die-fensterprobe.md"
fenster "Here-Document ueber mehrere Zeilen"   0 "git add harmlos.md && git commit -F - <<'NACHRICHT'"$'\n'"Erste Zeile der Nachricht"$'\n'"zweite Zeile"$'\n'"NACHRICHT"
fenster "Kommentar hinter dem Befehl"          0 "git add harmlos.md # ein Kommentar, laenger als das Fenster"
fenster "Nachricht in doppelten Anfuehrungen"  0 "git add harmlos.md && git commit -m \"eine Nachricht, laenger als das Fenster\""
fenster "Expansion in doppelten Anfuehrungen"  2 "git add harmlos.md && git commit -m \"eine Nachricht mit \$HOME am Ende\""
fenster "Umleitung am Ende"                    0 "git add harmlos.md 2>&1"
rm -f ablage-mit-langem-namen-fuer-die-fensterprobe.md zugang-mit-langem-namen-fuer-die-probe.env
else
  echo "  (lange Faelle abgeschaltet: GUARD_LANGE_FAELLE=0)"
fi

echo
echo "Fenstergroesse (gemessen, nicht ueber die Laufzeit):"
# Die langen Faelle belegen das Fenster nur ueber das Zeitlimit, und ob ein Rechner es
# reisst, haengt von seiner Geschwindigkeit ab (#45: ohne Fenster auf dem Mac 4 Faelle im
# Zeitlimit, auf dem Linux-Runner 2). Hier wird das Fenster selbst gemessen: Der Guard laeuft
# mit bash -x, und jede Zuweisung mark="$rest" zeigt den Ausschnitt eines Zerlegungsschritts.
# Bei 2.000 Zeichen Eingabe ist die laengste dieser Zeilen mit Fenster 667 Zeichen lang
# (FENSTER=512, FENSTER_MIN=128), ohne Fenster so lang wie die Eingabe. Grenze: 1.000.
mkdir -p fensterablage
fpfade="git add"; i=0
while [ ${#fpfade} -lt 2000 ]; do
  d=$(printf 'fensterablage/datei-%05d.txt' "$i"); : > "$d"; fpfade="$fpfade $d"; i=$((i+1))
done
printf '%s' "$fpfade" | jq -Rs --arg cwd "$PWD" '{cwd: $cwd, tool_name: "Bash", tool_input: {command: .}}' \
  > "$arbeitsplatz/fenster.json"
read -r fschritte flaengste <<EOF
$(bash -x "$GUARD" <"$arbeitsplatz/fenster.json" 2>&1 >/dev/null \
  | awk '/^\++ mark=/ {n++; if (length($0) > m) m = length($0)} END {print n + 0, m + 0}')
EOF
# Ohne Schritte waere die Messung leer und bewiese nichts.
if [ "$fschritte" -gt 0 ] && [ "$flaengste" -le 1000 ]; then
  printf '  ok    %-46s (%s Schritte, laengste Zeile %s)\n' "Fenster begrenzt den Arbeitsausschnitt" "$fschritte" "$flaengste"; ok=$((ok+1))
else
  printf '  FEHL  %-46s (%s Schritte, laengste Zeile %s, erlaubt 1000)\n' "Fenster begrenzt den Arbeitsausschnitt" "$fschritte" "$flaengste"; fehl=$((fehl+1))
fi
rm -rf fensterablage

echo
echo "Fail-closed ohne jq:"
# Ohne jq kann der Guard nichts pruefen. Frueher lief er still durch.
mkdir -p leerer_pfad
echo "GEHEIM=1" > .env
# Verlangt Exit 2 UND die Guard-Meldung (N-M2): Ein fehlender Guard (Exit 127) oder ein
# anderer Fehler zaehlt nicht als Block.
printf '{"tool_input":{"command":"git add -A"}}' \
  | PATH="$arbeitsplatz/leerer_pfad" /bin/bash "$GUARD" >/dev/null 2>"$arbeitsplatz/ohne-jq.err"
code=$?
if [ "$code" -eq 2 ] && grep -q 'jq fehlt' "$arbeitsplatz/ohne-jq.err"; then
  printf '  ok    %-46s (Code 2)\n' "ohne jq blockt der Guard"; ok=$((ok+1))
else
  printf '  FEHL  %-46s (Code %s, erwartet 2 mit Meldung)\n' "ohne jq blockt der Guard" "$code"; fehl=$((fehl+1))
fi
rm -f .env

echo
echo "Fail-closed bei Werkzeugausfall vor der Relevanzentscheidung (Fixrunde 2 zu #45):"
# Zwei Arten: Das Werkzeug fehlt ganz (PATH ohne es), oder genau ein Aufruf scheitert mit
# Exit 23 (Attrappe vor dem echten Werkzeug; sie scheitert nur, wenn ihre Argumente MUSTER
# enthalten, sonst ruft sie das echte Werkzeug). Verlangt sind Exit 2 und die Meldung, die
# das Werkzeug nennt: Ohne die Pruefung liefe der Guard bei .env mit Exit 0 durch.
werkzeuge="$arbeitsplatz/werkzeuge"; attrappen="$arbeitsplatz/attrappen"
mkdir -p "$werkzeuge" "$attrappen"
# Ein ln je Verzeichnis statt je Datei (der Rot-Beweis laeuft die Suite oft). Vorhandene Namen
# bleiben: Das erste Verzeichnis im PATH gewinnt, wie beim Aufruf.
alt_ifs="$IFS"; IFS=:
for verz in $PATH; do
  [ -d "$verz" ] && ln -s "$verz"/* "$werkzeuge"/ 2>/dev/null
done
IFS="$alt_ifs"
cat > "$attrappen/attrappe" <<'EOF'
#!/bin/sh
n=${0##*/}
if [ "$n" = "$AUSFALL_WERKZEUG" ]; then
  case "$*" in *"$AUSFALL_MUSTER"*) exit 23 ;; esac
fi
exec "$AUSFALL_ECHT/$n" "$@"
EOF
chmod +x "$attrappen/attrappe"
for n in awk tr sed grep wc; do ln -s attrappe "$attrappen/$n"; done
# werkzeug_fall NAME WERKZEUG ART MUSTER BEFEHL — ART fehlt|scheitert.
werkzeug_fall() {
  local name="$1" wz="$2" art="$3" muster="$4" json code pfad entfernt=""
  json=$(jq -n --arg cwd "$PWD" --arg command "$5" '{cwd: $cwd, tool_name: "Bash", tool_input: {command: $command}}')
  if [ "$art" = fehlt ]; then
    entfernt="$werkzeuge/$wz.weg"; mv "$werkzeuge/$wz" "$entfernt"; pfad="$werkzeuge"
  else
    pfad="$attrappen:$werkzeuge"
  fi
  printf '%s' "$json" | AUSFALL_WERKZEUG="$wz" AUSFALL_MUSTER="$muster" AUSFALL_ECHT="$werkzeuge" \
    PATH="$pfad" "$GUARD" >/dev/null 2>"$arbeitsplatz/werkzeug.err"; code=$?
  [ -z "$entfernt" ] || mv "$entfernt" "$werkzeuge/$wz"
  if [ "$code" -eq 2 ] && grep -q "Werkzeug $wz fehlt oder ist gescheitert" "$arbeitsplatz/werkzeug.err"; then
    printf '  ok    %-46s (Code 2)\n' "$name"; ok=$((ok+1))
  else
    printf '  FEHL  %-46s (Code %s, erwartet 2 mit Meldung zu %s)\n' "$name" "$code" "$wz"; fehl=$((fehl+1))
  fi
}
echo "GEHEIM=1" > .env
# Ohne Ausfall sperrt beides wegen .env: Der Fall verlangt deshalb die Werkzeugmeldung.
for wz in awk tr sed grep wc; do
  werkzeug_fall "$wz fehlt, git add .env"          "$wz" fehlt "" "git add .env"
  werkzeug_fall "$wz fehlt, Expansion bei .env"    "$wz" fehlt "" 'x=$(true)'
done
# Muster waehlen genau einen Aufruf: das awk-Programm, das ERSTE tr der Kette (nicht das
# letzte, dessen Status auch ohne pipefail zaehlte), das sed-Programm, das zweite grep.
werkzeug_fall "awk scheitert, git add .env"         awk scheitert 'fort ='    "git add .env"
werkzeug_fall "awk scheitert, Expansion bei .env"   awk scheitert 'fort ='    'x=$(true)'
werkzeug_fall "tr scheitert, git add .env"          tr  scheitert "-d \"'"    "git add .env"
werkzeug_fall "tr scheitert, Expansion bei .env"    tr  scheitert "-d \"'"    'x=$(true)'
werkzeug_fall "sed scheitert, git add .env"         sed scheitert "s/'"       "git add .env"
werkzeug_fall "sed scheitert, Expansion bei .env"   sed scheitert "s/'"       'x=$(true)'
werkzeug_fall "grep scheitert, git add .env"        grep scheitert 'git[^a-z' "git add .env"
werkzeug_fall "grep scheitert, Expansion bei .env"  grep scheitert 'git[^a-z' 'x=$(true)'
werkzeug_fall "wc scheitert, git add .env"          wc  scheitert '-c'        "git add .env"
werkzeug_fall "wc scheitert, Expansion bei .env"    wc  scheitert '-c'        'x=$(true)'
# Eingabeleser (Probe C2 der Codex-Pruefung zu #45): Ein Strom aus {} und einem Objekt mit
# git add .env. Die Attrappe gibt nur die erste Zeile weiter und scheitert. Ohne Pruefung des
# Status galt {} als Eingabe ohne Befehl, Exit 0.
mkdir -p "$arbeitsplatz/attrappe-cat"
printf '#!/bin/sh\nIFS= read -r zeile\nprintf "%%s\\n" "$zeile"\nexit 23\n' > "$arbeitsplatz/attrappe-cat/cat"
chmod +x "$arbeitsplatz/attrappe-cat/cat"
strom="{}
$(jq -cn --arg cwd "$PWD" '{cwd: $cwd, tool_name: "Bash", tool_input: {command: "git add .env"}}')"
printf '%s\n' "$strom" | PATH="$arbeitsplatz/attrappe-cat:$werkzeuge" "$GUARD" >/dev/null 2>"$arbeitsplatz/werkzeug.err"; code=$?
if [ "$code" -eq 2 ] && grep -q "Werkzeug cat fehlt oder ist gescheitert" "$arbeitsplatz/werkzeug.err"; then
  printf '  ok    %-46s (Code 2)\n' "cat scheitert nach der ersten Zeile"; ok=$((ok+1))
else
  printf '  FEHL  %-46s (Code %s, erwartet 2 mit Meldung zu cat)\n' "cat scheitert nach der ersten Zeile" "$code"; fehl=$((fehl+1))
fi
rm -f .env
# Eigene Musterdatei: Die Zeilen liest der Guard ohne tr. Frueher entfernte tr den Leerraum;
# scheiterte es, waren alle Muster leer, die Vorgaben galten, und kunden-*.csv kam durch.
# muster_fall NAME MODUS ART — MODUS hook|staged, ART fehlt|scheitert (tr mit [:space:]).
muster_fall() {
  local name="$1" modus="$2" art="$3" code pfad entfernt="" json
  if [ "$art" = fehlt ]; then
    entfernt="$werkzeuge/tr.weg"; mv "$werkzeuge/tr" "$entfernt"; pfad="$werkzeuge"
  else
    pfad="$attrappen:$werkzeuge"
  fi
  if [ "$modus" = staged ]; then
    AUSFALL_WERKZEUG=tr AUSFALL_MUSTER='[:space:]' AUSFALL_ECHT="$werkzeuge" \
      PATH="$pfad" "$GUARD" --staged </dev/null >/dev/null 2>&1; code=$?
  else
    json=$(jq -n --arg cwd "$PWD" '{cwd: $cwd, tool_name: "Bash", tool_input: {command: "git add -A"}}')
    printf '%s' "$json" | AUSFALL_WERKZEUG=tr AUSFALL_MUSTER='[:space:]' AUSFALL_ECHT="$werkzeuge" \
      PATH="$pfad" "$GUARD" >/dev/null 2>&1; code=$?
  fi
  [ -z "$entfernt" ] || mv "$entfernt" "$werkzeuge/tr"
  if [ "$code" -eq 2 ]; then
    printf '  ok    %-46s (Code 2)\n' "$name"; ok=$((ok+1))
  else
    printf '  FEHL  %-46s (Code %s, erwartet 2)\n' "$name" "$code"; fehl=$((fehl+1))
  fi
}
mkdir -p .claude && printf '# eigene Muster\nkunden-*.csv\n' > .claude/geschuetzte-pfade
echo "a,b" > kunden-liste.csv
muster_fall "tr fehlt, eigenes Muster, Hook"          hook   fehlt
muster_fall "tr scheitert, eigenes Muster, Hook"      hook   scheitert
git add -f kunden-liste.csv
muster_fall "tr fehlt, eigenes Muster, --staged"      staged fehlt
muster_fall "tr scheitert, eigenes Muster, --staged"  staged scheitert
git rm -q --cached kunden-liste.csv; rm -f kunden-liste.csv .claude/geschuetzte-pfade

echo
echo "Zeichenpruefung in jeder Spracheinstellung (Fixrunde 2 zu #45):"
# Unter ja_JP.SJIS kam 'probe-<U+0780>.md' frueher durch (Codex 22.12.). Fehlt eine
# Spracheinstellung auf dem Rechner, steht der Fall sichtbar als uebersprungen da.
probe_datei="probe-"$'\xde\x80'".md"; printf 'x\n' > "$probe_datei"
locale_da() { locale -a 2>/dev/null | tr 'A-Z' 'a-z' | sed 's/utf-8/utf8/' | grep -qx "$(printf '%s' "$1" | tr 'A-Z' 'a-z' | sed 's/utf-8/utf8/')"; }
utf8=""; for l in en_US.UTF-8 C.UTF-8 de_DE.UTF-8; do locale_da "$l" && { utf8="$l"; break; }; done
for l in C "${utf8:-en_US.UTF-8}" ja_JP.SJIS; do
  if [ "$l" != C ] && ! locale_da "$l"; then
    printf '  skip  %-46s (Spracheinstellung fehlt)\n' "Nicht-ASCII in Quotes unter $l"; continue
  fi
  code=$(jq -n --arg cwd "$PWD" --arg command "git add '$probe_datei'" \
    '{cwd: $cwd, tool_name: "Bash", tool_input: {command: $command}}' | LC_ALL="$l" "$GUARD" >/dev/null 2>&1; echo $?)
  if [ "$code" -eq 2 ]; then
    printf '  ok    %-46s (Code 2)\n' "Nicht-ASCII in Quotes unter $l"; ok=$((ok+1))
  else
    printf '  FEHL  %-46s (Code %s, erwartet 2)\n' "Nicht-ASCII in Quotes unter $l" "$code"; fehl=$((fehl+1))
  fi
done
rm -f "$probe_datei"

if [ "${GUARD_LANGE_FAELLE:-1}" = 1 ]; then
echo
echo "Empfohlener Weg fuer lange Commit-Texte:"
# Die Meldungen raten zu git commit -F - mit Here-Document. Der Weg muss auch mit langem Text
# voller $, " und Backslash durchlaufen (rund 42.000 Bytes, unter der Laengengrenze).
lang_text=""; for ((i = 1; i <= 1500; i++)); do lang_text="$lang_text"'a $x "b" c d e f g h \n '"$i"$'\n'; done
pruefe "langer Text per -F - und Here-Document"  0 "git add harmlos.md && git commit -F - <<'NACHRICHT'"$'\n'"Titel"$'\n'"$lang_text""NACHRICHT"
unset lang_text
fi

echo
# GUARD_KONTEXT=0 laesst die Kontext-Suite aus: nur fuer Mutanten des Rot-Beweises, deren Fall
# oben steht (sie braucht rund drei Viertel der Laufzeit einer Suite).
if [ "${GUARD_KONTEXT:-1}" = 1 ]; then
  if ! GUARD="$GUARD" "$VORLAGEN/tests/test-git-kontext.sh"; then fehl=$((fehl+1)); fi
fi
echo "$ok bestanden, $fehl fehlgeschlagen"
[ "$fehl" -eq 0 ]
