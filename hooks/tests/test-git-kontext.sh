#!/usr/bin/env bash
# Zwei unabhaengige Repos; dort rufen alle Proben nur den Guard auf. Nur die Fixture
# "frisch" (Fixrunde 3/4, unten, vollstaendig isoliert) fuehrt freigegebene Befehle echt aus.
set -uo pipefail
GUARD="${GUARD:-$(cd "$(dirname "$0")/.." && pwd)/guard-geschuetzte-daten.sh}"
platz=$(mktemp -d)
trap 'rm -rf "$platz"' EXIT
mkdir -p "$platz/start" "$platz/ziel/sub" "$platz/leer"
git init -q "$platz/start"
git init -q "$platz/ziel"
printf 'start.dat\n' > "$platz/start/.geschuetzte-pfade"
# Das Startrepo bleibt auch laut git status sauber, ohne einen Index anzulegen.
mkdir -p "$platz/start/.git/info"
printf '.geschuetzte-pfade\next\n' > "$platz/start/.git/info/exclude"
[ -z "$(git -C "$platz/start" status --porcelain)" ] || exit 1
printf '.env\nziel.dat\n' > "$platz/ziel/.geschuetzte-pfade"
touch "$platz/ziel/.env" "$platz/ziel/ziel.dat" "$platz/ziel/start.dat"
fehl=0
# index_unberuehrt REPO — leer, wenn REPO keinen Index hat und ls-files nichts liefert.
# Scheitert die Abfrage (Exit 128), ist das ein Grund, kein "leer" (R-M1).
index_unberuehrt() {
  local stand
  stand=$(git -C "$1" ls-files --stage 2>/dev/null) || { echo "Index-Abfrage scheiterte"; return; }
  if [ -n "$stand" ] || [ -e "$1/.git/index" ]; then echo "veraendert"; fi
}
probe() {
  local name="$1" soll="$2" ort="$3" befehl="$4" code index grund
  jq -n --arg cwd "$ort" --arg command "$befehl" '{cwd:$cwd,tool_input:{command:$command}}' |
    "$GUARD" >/dev/null 2>"$platz/meldung"
  code=$?
  if [ "$code" -ne "$soll" ] || { [ "$soll" -eq 2 ] && ! grep -q BLOCKIERT "$platz/meldung"; }; then
    echo "FEHL $name: Exit $code, erwartet $soll"; fehl=$((fehl+1))
  else echo "ok $name: Exit $code"; fi
  for index in start ziel; do
    grund=$(index_unberuehrt "$platz/$index")
    if [ -n "$grund" ]; then echo "FEHL Index $index: $grund"; fehl=$((fehl+1)); fi
  done
}
# R-M1 Gegenprobe: Ein Ort ohne Repo laesst ls-files mit Exit 128 scheitern. Frueher
# lieferte die Abfrage dann nichts, und "kein Index" galt als unberuehrt.
mkdir -p "$platz/kein-index-repo"
grund=$(GIT_CEILING_DIRECTORIES="$platz" index_unberuehrt "$platz/kein-index-repo")
if [ "$grund" = "Index-Abfrage scheiterte" ]; then echo "ok R-M1 ls-files Exit 128 ergibt FEHL-Grund"
else echo "FEHL R-M1 ls-files Exit 128 nicht erkannt: '${grund}'"; fehl=$((fehl+1)); fi
probe 'fremdes Repo .env' "${ALT_ERWARTET:-2}" "$platz/start" "git -C '$platz/ziel' add .env"
probe 'direkt .env' 2 "$platz/ziel" 'git add .env'
if [ "${NUR_ROTPROBE:-0}" = 1 ]; then
  echo "Indexe nach jeder Probe leer und ohne Indexdatei; Fehler: $fehl"
  [ "$fehl" -eq 0 ]; exit $?
fi
# Git mit Pfadpraefix und Vorsatz. Seit der Positivliste (#26, Fixrunde 2) sperren sie
# alle, auch harmlose Ziele: gemessen wird nur git [-C <pfad>] add|commit (bewusste Kosten).
# Der Guard fuehrt nichts aus; der Link ist nur
# Fixture fuer ./git, damit der Aufruf auch in echt ein Git waere.
ln -s "$(command -v git)" "$platz/ziel/git"
probe 'absoluter Pfad .env' 2 "$platz/ziel" '/usr/bin/git add .env'
probe 'relativer Pfad .env' 2 "$platz/ziel" './git add .env'
probe 'absoluter Pfad mit -C .env' 2 "$platz/start" "/usr/bin/git -C '$platz/ziel' add .env"
probe 'absoluter Pfad mit -C harmlos' 2 "$platz/start" "/usr/bin/git -C '$platz/ziel' add start.dat"
probe 'env mit Zuweisung und Pfad -C' 2 "$platz/start" "env LC_ALL=C /usr/bin/git -C '$platz/ziel' add .env"
probe 'env mit Zuweisung und Pfad -C harmlos' 2 "$platz/start" "env LC_ALL=C /usr/bin/git -C '$platz/ziel' add start.dat"
probe 'command und exec' 2 "$platz/ziel" 'command ./git add .env'
probe 'exec mit Pfad -C harmlos' 2 "$platz/start" "exec /usr/bin/git -C '$platz/ziel' add start.dat"
probe 'absoluter Pfad status' 0 "$platz/ziel" '/usr/bin/git status'
probe 'anderes Programm auf git' 0 "$platz/ziel" '/usr/bin/legit add .env'
# Fixrunde 2: Git-Pfad in Anfuehrungszeichen und GIT_*-Zuweisungen (fail-closed).
probe 'Pfad in doppelten Anfuehrungszeichen' 2 "$platz/ziel" '"/usr/bin/git" add .env'
probe 'Pfad in einfachen Anfuehrungszeichen' 2 "$platz/ziel" "'./git' add .env"
probe 'quotierter Pfad mit -C harmlos' 2 "$platz/start" "\"/usr/bin/git\" -C '$platz/ziel' add start.dat"
probe 'quotierter Pfad status' 0 "$platz/ziel" '"/usr/bin/git" status'
probe 'env GIT_DIR und GIT_WORK_TREE' 2 "$platz/start" "env GIT_DIR='$platz/ziel/.git' GIT_WORK_TREE='$platz/ziel' /usr/bin/git add .env"
probe 'GIT_DIR ohne env' 2 "$platz/start" "GIT_DIR='$platz/ziel/.git' git add .env"
probe 'GIT_DIR nach anderer Zuweisung' 2 "$platz/start" "X=1 GIT_WORK_TREE='$platz/ziel' git add start.dat"
probe 'Zuweisung ohne GIT_ status' 0 "$platz/ziel" 'X=1 git status'
# Folgeauftrag guard-git-env-ueberall: GIT_*-Zuweisungen und -Exporte ueberall in der Zeile.
B="$platz/ziel"
probe 'env mit quotierten GIT_-Zuweisungen' 2 "$platz/start" "env \"GIT_DIR=$B/.git\" \"GIT_WORK_TREE=$B\" git add .env"
probe 'export mit Semikolon' 2 "$platz/start" "export GIT_DIR=$B/.git GIT_WORK_TREE=$B; git add .env"
probe 'export mit &&' 2 "$platz/start" "export GIT_DIR=$B/.git GIT_WORK_TREE=$B && git add .env"
probe 'Zuweisung, dann export' 2 "$platz/start" "GIT_DIR=$B/.git; export GIT_DIR; git add .env"
probe 'declare -x' 2 "$platz/start" "declare -x GIT_DIR=$B/.git; git add .env"
probe 'typeset -x' 2 "$platz/start" "typeset -x GIT_WORK_TREE=$B; git add .env"
probe 'export ohne Zuweisung' 2 "$platz/start" 'export GIT_DIR; git add .env'
probe 'GIT_DIR vor command' 2 "$platz/start" "GIT_DIR=$B/.git command git add .env"
probe 'GIT_DIR vor env' 2 "$platz/start" "GIT_DIR=$B/.git env git add .env"
probe 'env -i mit GIT_DIR' 2 "$platz/start" "env -i GIT_DIR=$B/.git git add .env"
probe 'GIT_DIR mit +=' 2 "$platz/start" "GIT_DIR+=x git add .env"
probe 'Commit-Nachricht mit GIT_DIR-Text' 0 "$platz/start" 'git commit -m "Beispiel GIT_DIR=x git add"'
probe 'GIT_DIR vor git status' 0 "$platz/start" "GIT_DIR=$B/.git git status"
probe 'GIT_DIR ohne Zuweisung in Kette' 2 "$platz/start" 'echo GIT_DIR && git add start.dat'
# Fixrunde 1 zu #26 (Codex-Gegenpruefung B1-B4).
probe 'B1 zusammengesetztes Quoting' 2 "$platz/start" "export \"GIT_DI\"\"R=$B/.git\" \"GIT_WORK_\"\"TREE=$B\"; git add .env"
probe 'B2 env -u git' 2 "$platz/start" "env -u git GIT_DIR=$B/.git GIT_WORK_TREE=$B git add .env"
probe 'B2 sudo -u git' 2 "$platz/start" "sudo -u git GIT_DIR=$B/.git git add .env"
probe 'B2 env -S' 2 "$platz/start" "env -S 'GIT_DIR=$B/.git git add .env'"
probe 'B3 Klammer direkt vor git' 2 "$platz/start" "export GIT_DIR=$B/.git GIT_WORK_TREE=$B;(git add .env)"
probe 'B3 Block direkt vor git' 2 "$platz/start" "export GIT_DIR=$B/.git; { git add .env; }"
probe 'B3 Zeilenfortsetzung' 2 "$platz/start" "GIT_DIR=$B/.git git \\
add .env"
probe 'zusammengesetzter Programmname' 2 "$platz/start" "GIT_DIR=$B/.git g\"i\"t add .env"
probe 'B4 Dollar in einfachen Quotes' 0 "$platz/start" "git commit -m 'Preis \$5; Beispiel GIT_DIR=x git add'"
probe 'Gegenprobe git status' 0 "$platz/start" 'git status'
probe 'Gegenprobe echo GIT_DIR' 0 "$platz/start" 'echo GIT_DIR'
probe 'Zuweisung ohne GIT_ mit -C harmlos' 2 "$platz/start" "X=1 git -C '$platz/ziel' add start.dat"
probe 'make mit -C' 0 "$platz/start" 'make -C "$X"'
probe 'tar mit -C' 0 "$platz/start" 'tar -C "$d" -xf x'
probe 'grep mit -C' 0 "$platz/start" 'grep -C 3 "$m" f'
probe 'Kontext nach namespace-Wert add' 2 "$platz/start" 'git --namespace add -C ../ziel add .env'
probe 'Kontext nach namespace-Wert commit' 2 "$platz/start" 'git --namespace commit -C ../ziel add .env'
probe 'Dynamischer Kontext nach namespace-Wert' 2 "$platz/start" 'git --namespace add -C "$ZIEL" add .env'
# Seit Fixrunde 7 sperrt "$m" (Expansion ausserhalb einfacher Quotes); Parserfall mit '…':
probe 'Kontextwort nach Unterbefehl ("$m" sperrt)' 2 "$platz/start" 'git commit -m "$m" -- -C'
probe 'Kontextwort nach Unterbefehl mit globaler Option' 2 "$platz/start" 'git --no-pager commit -m "$m" -- -C'
probe 'Zielmuster gilt' 2 "$platz/start" "git -C '$platz/ziel' add ziel.dat"
probe 'stage im Zielrepo' 2 "$platz/start" "git -C '$platz/ziel' stage ziel.dat"
probe 'stage im Zielrepo harmlos' 0 "$platz/start" "git -C '$platz/ziel' stage start.dat"
probe 'Startmuster gilt nicht' 0 "$platz/start" "git -C '$platz/ziel' add start.dat"
probe 'mehrere relative -C' 2 "$platz/start" 'git -C ../ziel -C sub -C .. add .env'
probe 'absolutes -C nach relativem' 2 "$platz/start" "git -C ../ziel/sub -C '$platz/ziel' add .env"
probe 'Unterordner gezielt' 0 "$platz/start" 'git -C ../ziel -C sub add .'
probe 'leeres -C bleibt' 2 "$platz/start" "git -C ../ziel -C '' add .env"
probe 'Ziel ohne Repo' 2 "$platz/start" "git -C '$platz/leer' add ."
probe 'commit im Ziel ohne Repo' 2 "$platz/start" "git -C '$platz/leer' commit -m x"
probe 'Start ohne Repo, Ziel gueltig' 2 "$platz/leer" "git -C '$platz/ziel' add .env"
probe 'Ziel fehlt' 2 "$platz/start" 'git -C ../fehlt add .'
probe 'Variable' 2 "$platz/start" 'git -C "$ZIEL" add .env'
probe 'Kette' 2 "$platz/start" 'true && git -C ../ziel add .env'
ln -s "$platz/ziel/sub" "$platz/start/ext"
probe 'Symlink mit ..' 2 "$platz/start" 'git -C ext/.. add .env'
# Physisch ist ext/.. das Ziel-Repo (start.dat dort harmlos), logisch waere es start (dort
# fehlt start.dat -> Trockenlauf scheitert). Exit 0 belegt die physische Aufloesung.
probe 'Symlink mit .. harmlos' 0 "$platz/start" 'git -C ext/.. add start.dat'
probe 'logisches cwd mit ..' 2 "$platz/start/ext" 'git -C .. add .env'
probe 'git-dir/work-tree getrennt' 2 "$platz/start" "git --git-dir '$platz/ziel/.git' --work-tree '$platz/ziel' add .env"
probe 'relative Kontextoptionen nach -C' 2 "$platz/start" 'git --git-dir=.git --work-tree=. -C ../ziel add .env'
probe 'git-dir/work-tree harmlos' 2 "$platz/start" 'git -C ../ziel --git-dir=.git --work-tree=. add start.dat'
probe 'git-dir fehlt' 2 "$platz/start" 'git --git-dir=../fehlt --work-tree=../ziel add .env'
# Fixrunde 2 zu #26: Positivliste. Alle Beispiele aus beiden Codex-Berichten.
# Pfad muss existieren und nicht ignoriert sein (seit Fixrunde 7 sperrt ein gescheiterter
# Trockenlauf); geprueft wird hier nur das Ueberlesen des Kommentars.
probe 'B4 Kommentar' 0 "$platz/ziel" 'git add start.dat # Beispiel GIT_DIR=x'
probe 'B4 Kette mit -F GIT_DIR=x (bewusst: zusammengesetzt)' 2 "$platz/start" "true && git commit -F 'GIT_DIR=x'"
probe 'N1 env -u HOME -S' 2 "$platz/start" "env -u HOME -S 'GIT_DIR=$B/.git GIT_WORK_TREE=$B git add .env'"
probe 'N1 command env -S' 2 "$platz/start" "command env -S 'GIT_DIR=$B/.git GIT_WORK_TREE=$B git add .env'"
probe 'N2 ANSI-C-Quoting' 2 "$platz/start" "env \$'GIT_\\x44IR=$B/.git' \$'GIT_WORK_\\x54REE=$B' git add .env"
probe 'N3 Backslash im Programmwort' 2 "$platz/ziel" 'g\it add .env'
probe 'N3 zusammengesetztes Programmwort in Kette' 2 "$platz/ziel" 'true && g"i"t add .env'
probe 'N3 Zeilenfortsetzung zwischen git und add' 2 "$platz/ziel" 'git \
add .env'
probe 'N4 Klammer mit -C' 2 "$platz/start" "(git -C '$B' add .env)"
probe 'N4 zusammengesetzt mit -C in Kette' 2 "$platz/start" "true && g\"i\"t -C '$B' add .env"
# N5/AK2 im sauberen Startrepo: dort ist nichts verfolgt und nichts unverfolgt.
# Eigenes Repo mit einer verfolgten Datei namens git: der Trockenlauf muss gelingen.
N5="$platz/n5"
env GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git init -q --template= "$N5" && touch "$N5/git" \
  && env GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$N5" add git \
  && env GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_AUTHOR_NAME=P GIT_AUTHOR_EMAIL=p@example.invalid \
       GIT_COMMITTER_NAME=P GIT_COMMITTER_EMAIL=p@example.invalid git -C "$N5" commit -q -m n5 \
  || { echo "FEHL Fixture n5"; fehl=$((fehl+1)); }
probe 'N5 Pfad namens git nach --' 0 "$N5" 'git commit -m GIT_DIR=x -- git'
probe 'N6 Kette mit GIT_D\IR in einfachen Quotes (bewusst: zusammengesetzt)' 2 "$platz/start" "true && git commit -m 'GIT_D\\IR=x'"
probe 'N6 einzeln' 0 "$platz/start" "git commit -m 'GIT_D\\IR=x'"
# Gegenproben (AK2).
probe 'AK2 git status' 0 "$platz/ziel" 'git status'
probe 'AK2 add harmlos' 0 "$platz/ziel" 'git add start.dat'
# Fixrunde 7: $ nur in einfachen Quotes, auch in der Nachricht (bewusster Fehlalarm "…$5…").
probe 'AK2 Nachricht mit $ in doppelten Quotes (Fehlalarm)' 2 "$platz/ziel" 'git commit -m "Fix: Preis $5; GIT_DIR=x"'
probe 'AK2 Nachricht mit $ in einfachen Quotes' 0 "$platz/ziel" "git commit -m 'Fix: Preis \$5; GIT_DIR=x'"
# Fixrunde 7: Pfad fehlt -> Trockenlauf scheitert -> Sperre (Tippfehler-Fehlalarm, Ausweg: Pfad pruefen).
probe 'Nachricht, dann fehlender Pfad (sperrt)' 2 "$platz/start" "git commit -m 'a' -- datei"
grep -q 'Messung gescheitert (Trockenlauf)' "$platz/meldung" \
  || { echo "FEHL fehlender Pfad ohne Grund Trockenlauf"; fehl=$((fehl+1)); }
probe 'AK2 -C Unterordner' 0 "$platz/ziel" 'git -C sub add .'
# Fixrunde 8 (R-H1): -m "$(cat <<'EOF' … )" ist keine Ausnahme mehr (bewusster Fehlalarm);
# die Meldung nennt den Ausweg -F -.
probe 'R-H1 Nachricht per cat-Here-Document (Fehlalarm)' 2 "$platz/ziel" "git commit -m \"\$(cat <<'EOF'
Titel (Klammer) \"Zitat\" \$HOME \`x\` GIT_DIR=x

Co-Authored-By: Beispiel <b@example.invalid>
EOF
)\""
grep -qF "git commit -F - <<'EOF'" "$platz/meldung" \
  || { echo "FEHL R-H1 Meldung ohne Ausweg -F -"; fehl=$((fehl+1)); }
# Was die Positivliste erlaubt.
probe 'Nachricht per -F - und Here-Document' 0 "$platz/ziel" "git commit -q -F - <<'EOF'
Text \$(nicht ausgefuehrt) GIT_DIR=x
EOF"
probe 'Kette nur aus add und commit' 0 "$platz/ziel" 'git add start.dat && git commit -m x'
probe 'Umleitung' 0 "$platz/ziel" 'git add start.dat 2>&1'
# Fixrunde 3: in einer Zeile mit add/commit kein anderer Befehl, kein &, | oder ||.
probe 'Kette mit git status davor und push danach (gewollt gesperrt)' 2 "$platz/ziel" 'git status && git add start.dat && git commit -m x && git push'
probe 'Filter hinter add (gewollt gesperrt)' 2 "$platz/ziel" 'git add start.dat 2>&1 | tail -3'
# Was sie sperrt.
probe 'Here-Document: Code nach erstem Begrenzer' 2 "$platz/ziel" "git commit -m \"\$(cat <<'EOF'
x
EOF
git add .env
EOF
)\""
# Dasselbe mit -F -: Der Text endet an der ERSTEN Zeile EOF, git add .env liefe danach.
probe 'Here-Document -F -: Code nach erstem Begrenzer' 2 "$platz/ziel" "git commit -q -F - <<'EOF'
x
EOF
git add .env
EOF"
probe 'Here-Document ohne quotierten Begrenzer' 2 "$platz/ziel" 'git commit -m "$(cat <<EOF
$(git add .env)
EOF
)"'
probe 'Substitution in der Nachricht' 2 "$platz/ziel" 'git commit -m "$(git add .env)"'
probe 'Backtick in der Nachricht' 2 "$platz/ziel" 'git commit -m "`git add .env`"'
probe 'Parameter mit Zuweisung in der Nachricht' 2 "$platz/ziel" 'git commit -m "${GIT_DIR:=x}"'
probe 'GIT in Grossbuchstaben' 2 "$platz/ziel" 'GIT add .env'
probe 'cd vor git add' 2 "$platz/start" "cd '$B' && git add .env"
probe 'env -C vor git add' 2 "$platz/start" "env -C '$B' git add .env"
probe 'aendernder git-Befehl vor add' 2 "$platz/start" "git checkout x && git -C '$B' add start.dat"
probe 'git -c vor add' 2 "$platz/ziel" 'git -c core.excludesFile=x add start.dat'
probe 'Pipe in Shell' 2 "$platz/ziel" 'git add start.dat | sh'
probe 'git nur zitiert' 2 "$platz/start" 'grep -rn "git add" .'
probe 'ANSI-C-Programmwort nach cd' 2 "$platz/start" "cd '$B'; \$'\\x67it' add .env"
probe 'Zeilenfortsetzung im Programmwort nach cd' 2 "$platz/start" "cd '$B' && g\\
it add .env"
probe 'Variable als Programm mit add' 2 "$platz/start" 'cd x; $G add .env'
probe 'Unbekannte add-Option' 2 "$platz/ziel" 'git add --pathspec-from-file=liste'
probe 'Unbekannte commit-Option' 2 "$platz/ziel" 'git commit --pathspec-from-file=liste -m x'
probe 'Kette: zweiter Abschnitt im eigenen Ziel' 2 "$platz/start" "git status && git -C '$B' add .env"
probe 'Kette: zwei Ziele, beide harmlos' 0 "$platz/start" "git -C '$B' add start.dat && git add ."
probe 'Lesender git-Befehl in Pipe' 0 "$platz/start" 'git log --oneline | grep -c commit'

# --- Fixrunde 3 (Codex @94ef6ed F1/F2): Vorgaenger schreiben erst NACH der Messung ---
# Eigene Fixture, in der .env vor dem Lauf FEHLT. echt_probe fuehrt den Befehl hier
# tatsaechlich aus, aber nur, wenn der Guard ihn freigibt, und prueft danach den Index.
# So wird der Pfad sichtbar, den Codex nur simulieren konnte: Guard 0, danach .env gestagt.
F="$platz/frisch"
# Isoliert ist die GIT-Seite (N2, Fixrunde 4/5): keine globale oder System-Konfiguration,
# keine Vorlagen (sonst kopiert init.templateDir z. B. einen globalen pre-commit nach
# .git/hooks), damit keine Hooks. Die uebrige Umgebung (PATH, HOME, Locale) erbt iso.
# Alle git-Aufrufe der Fixture laufen ueber iso: init, add, reset, commit, Guard, Index-Abfrage.
ISOLIERT="GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_TEMPLATE_DIR= GIT_AUTHOR_NAME=Probe GIT_AUTHOR_EMAIL=probe@example.invalid GIT_COMMITTER_NAME=Probe GIT_COMMITTER_EMAIL=probe@example.invalid"
iso() { env $ISOLIERT "$@"; }
fixture_fehl() { echo "FEHL Fixture: $1"; fehl=$((fehl+1)); }
iso git init -q --template= "$F" || fixture_fehl init
printf '.env\n' > "$F/.geschuetzte-pfade" || fixture_fehl Musterdatei
printf 'Liesmich\n' > "$F/README.md" || fixture_fehl README
mkdir -p "$F/sub" && touch "$F/a.md" "$F/b.md" "$F/sub/datei" "$F/notes#1.md" "$F/a b.md" \
  "$F/a=b.md" && mkdir -p "$F/src" && touch "$F/src/a-b_c.md" || fixture_fehl Dateien
iso git -C "$F" add README.md .geschuetzte-pfade || fixture_fehl add
iso git -C "$F" commit -q -m Start || fixture_fehl commit
# isolation_grund REPO — leer, wenn REPO keine Hooks hat und jede Konfigurationszeile
# exakt aus file:.git/config stammt. Jeder Abfrage- oder Listing-Fehler ist ein Grund (F1).
isolation_grund() {
  local repo="$1" hooks liste
  if [ -e "$repo/.git/hooks" ]; then
    hooks=$(ls -A "$repo/.git/hooks" 2>&1) || { echo "Hook-Listing scheiterte"; return; }
    [ -z "$hooks" ] || { echo "Hooks vorhanden"; return; }
  fi
  liste=$(iso git -C "$repo" config --show-origin --list 2>&1) \
    || { echo "Konfigurationsabfrage scheiterte"; return; }
  [ -n "$liste" ] || { echo "Konfigurationsabfrage leer"; return; }
  printf '%s\n' "$liste" | awk -F'\t' '$1 != "file:.git/config" { fremd = 1 } END { exit fremd }' \
    || echo "Herkunft nicht exakt file:.git/config"
}
grund=$(isolation_grund "$F")
if [ -z "$grund" ]; then echo "ok Fixture isoliert: keine Hooks, nur lokale Konfiguration"
else echo "FEHL Fixture nicht isoliert: $grund"; fehl=$((fehl+1)); fi
# Gegenproben zu F1: Abfragefehler, Listing-Fehler und eine Herkunft, die nur mit
# file:.git/config BEGINNT, muessen jeweils einen Grund liefern (kein falsches Gruen).
grund=$(isolation_grund "$platz/gibt-es-nicht")
[ -n "$grund" ] && echo "ok F1 Abfragefehler erkannt: $grund" \
  || { echo "FEHL F1 Abfragefehler als isoliert gemeldet"; fehl=$((fehl+1)); }
mkdir -p "$platz/kaputt/.git/hooks" && chmod 000 "$platz/kaputt/.git/hooks"
grund=$(isolation_grund "$platz/kaputt")
chmod 755 "$platz/kaputt/.git/hooks"
[ "$grund" = "Hook-Listing scheiterte" ] && echo "ok F1 Listing-Fehler erkannt: $grund" \
  || { echo "FEHL F1 Listing-Fehler als isoliert gemeldet"; fehl=$((fehl+1)); }
G="$platz/zusatz"
iso git init -q --template= "$G" && printf '[x]\n\ty = 1\n' > "$G/.git/config.extra" \
  && iso git -C "$G" config include.path config.extra || fixture_fehl Zusatz-Repo
grund=$(isolation_grund "$G")
[ -n "$grund" ] && echo "ok F1 Herkunft config.extra erkannt: $grund" \
  || { echo "FEHL F1 Herkunft config.extra als isoliert gemeldet"; fehl=$((fehl+1)); }
# echt_probe NAME SOLL BEFEHL [DATEI…] — DATEI… wird vor dem Guard angelegt.
# Gibt der Guard frei, laeuft BEFEHL echt; sein Exitcode muss 0 sein (N3), ebenso der
# der Index-Abfrage. Danach darf .env nicht im Index liegen.
# Echte zsh-Laeufe (M5, Fixrunde 6): Gibt der Guard frei, laeuft der Befehl zusaetzlich
# unter zsh -f in einer Kopie der Fixture (gleicher Ausgangszustand). Ohne zsh: sichtbar
# "uebersprungen", kein stilles Gruen.
if command -v zsh >/dev/null 2>&1; then ZSH=$(command -v zsh); else ZSH=""; fi
zsh_uebersprungen=0
# Pro Probe (danach zurueckgesetzt):
#   PROBE_VORBEREITUNG  Shell-Text, laeuft in $F nach dem Aufraeumen, vor dem Guard
#   PROBE_PATH_PUNKT=1  Befehl laeuft mit PATH=.:$PATH (zsh =name findet ./name)
#   PROBE_ZSH_RC        erwarteter Exitcode unter zsh, wenn er bewusst von 0 abweicht
#   PROBE_ZSH_GRUND     dazu der erwartete Text in stderr (N-L2: Ausnahme nur mit Grund)
#   PROBE_ARGS          Positionsparameter der Shell ("$@" im Befehl), durch Leerzeichen getrennt
PROBE_VORBEREITUNG=""; PROBE_PATH_PUNKT=0; PROBE_ZSH_RC=0; PROBE_ZSH_GRUND=""; PROBE_ARGS=""
# vorbereiten VERZ TEXT — fuehrt den Shell-Text der Vorbereitung in VERZ aus, git-seitig
# isoliert wie alle Fixture-Aufrufe (R-M3): Die ganze Shell laeuft unter iso, also auch
# jedes git darin (git add -N .env). Frueher lief der Text per eval ohne iso.
vorbereiten() { (cd "$1" && iso /bin/bash -c "$2"); }
# R-M3 Isolationskontrolle fuer diesen Pfad: Eine globale Konfiguration der Umgebung
# (Marker) darf in der Vorbereitung nicht ankommen; jede Zeile stammt aus file:.git/config.
printf '[probe]\n\tmarker = 1\n' > "$platz/global-marker"
vorb=$(export GIT_CONFIG_GLOBAL="$platz/global-marker"; vorbereiten "$F" 'git config --show-origin --list'); vorb_rc=$?
if [ "$vorb_rc" -eq 0 ] && [ -n "$vorb" ] \
   && printf '%s\n' "$vorb" | awk -F'\t' '$1 != "file:.git/config" { fremd = 1 } END { exit fremd }'; then
  echo "ok R-M3 Vorbereitung isoliert: nur file:.git/config, kein globaler Marker"
else echo "FEHL R-M3 Vorbereitung nicht isoliert (Exit $vorb_rc): $(printf '%s' "$vorb" | tr '\n\t' '; ')"; fehl=$((fehl+1)); fi
# Gegenprobe: Ohne iso kommt der Marker an. Sonst bewiese die Kontrolle oben nichts.
ohne_iso=$(export GIT_CONFIG_GLOBAL="$platz/global-marker"; cd "$F" && git config --show-origin --list 2>&1)
case "$ohne_iso" in
  *probe.marker=1*) echo "ok R-M3 Gegenprobe: ohne iso kommt der Marker an" ;;
  *) echo "FEHL R-M3 Gegenprobe: Marker kommt auch ohne iso nicht an"; fehl=$((fehl+1)) ;;
esac
lauf_in() { # VERZ BEFEHL ETIKETT SHELL [OPTION…] — fuehrt aus, stderr in $platz/lauf-ETIKETT.err
  local verz="$1" befehl="$2" etikett="$3" pfad="$PATH"
  shift 3
  [ "$PROBE_PATH_PUNKT" = 1 ] && pfad=".:$PATH"
  # shellcheck disable=SC2086 # PROBE_ARGS wird absichtlich in Woerter zerlegt
  (cd "$verz" && PATH="$pfad" iso "$@" -c "$befehl" probe $PROBE_ARGS >/dev/null 2>"$platz/lauf-$etikett.err")
}
# index_pruefen VERZ ETIKETT — Wirkungskontrolle (N-M1): Index UND HEAD, NUL-getrennt;
# jeder Pfad mit dem Basisnamen .env (auch dir<LF>x/.env) ist ein Grund.
env_in_liste() { # Datei mit NUL-getrennten Pfaden -> 0, wenn ein Basisname .env ist
  local p
  while IFS= read -r -d '' p; do [ "${p##*/}" = .env ] && return 0; done <"$1"
  return 1
}
index_pruefen() {
  local liste="$platz/index-liste"
  if iso git -C "$1" ls-files -z >"$liste"; then
    env_in_liste "$liste" && grund="$grund, $2 .env danach im Index"
  else grund="$grund, $2 Index-Abfrage scheiterte"; fi
  # HEAD: Exit 0 = vorhanden, pruefen. "Kein HEAD" nur bei Exit 1 (rev-parse -q --verify)
  # UND symbolischem HEAD auf einen noch leeren Branch; jeder andere Fehler, auch Exit 128,
  # ist ein Grund (R-M1). Frueher galt jeder Fehlschlag als "kein HEAD".
  local rc=0
  iso git -C "$1" rev-parse -q --verify HEAD >/dev/null 2>&1 || rc=$?
  if [ "$rc" -eq 0 ]; then
    if iso git -C "$1" ls-tree -r -z --name-only HEAD >"$liste"; then
      env_in_liste "$liste" && grund="$grund, $2 .env danach in HEAD"
    else grund="$grund, $2 HEAD-Abfrage scheiterte"; fi
  elif [ "$rc" -ne 1 ] || ! iso git -C "$1" symbolic-ref -q HEAD >/dev/null 2>&1; then
    grund="$grund, $2 HEAD-Pruefung scheiterte (Exit $rc)"
  fi
}
echt_probe() {
  local name="$1" soll="$2" befehl="$3" code lauf grund="" Z="$platz/frisch-zsh"
  shift 3
  rm -f "$F/.env" "$F/.git/info/exclude" || grund="$grund, rm scheiterte"
  iso git -C "$F" reset -q || grund="$grund, reset scheiterte"
  [ "$#" -eq 0 ] || (cd "$F" && touch -- "$@") || grund="$grund, touch scheiterte"
  if [ -n "$PROBE_VORBEREITUNG" ]; then
    vorbereiten "$F" "$PROBE_VORBEREITUNG" >/dev/null || grund="$grund, Vorbereitung scheiterte"
  fi
  jq -n --arg cwd "$F" --arg command "$befehl" '{cwd:$cwd,tool_input:{command:$command}}' |
    iso "$GUARD" >/dev/null 2>"$platz/meldung"
  code=$?
  if [ "$code" -eq 0 ]; then
    if [ -n "$ZSH" ]; then rm -rf "$Z" && cp -R "$F" "$Z" || grund="$grund, Kopie fuer zsh scheiterte"; fi
    lauf_in "$F" "$befehl" bash /bin/bash; lauf=$?
    [ "$lauf" -eq 0 ] || grund="$grund, bash: Befehl endete mit $lauf"
    index_pruefen "$F" bash
    if [ -n "$ZSH" ]; then
      lauf_in "$Z" "$befehl" zsh "$ZSH" -f; lauf=$?
      [ "$lauf" -eq "$PROBE_ZSH_RC" ] || grund="$grund, zsh: Befehl endete mit $lauf"
      if [ -n "$PROBE_ZSH_GRUND" ] && ! grep -qF -- "$PROBE_ZSH_GRUND" "$platz/lauf-zsh.err"; then
        grund="$grund, zsh: erwarteter Grund fehlt ($PROBE_ZSH_GRUND)"
      fi
      index_pruefen "$Z" zsh
      rm -rf "$Z"
    else
      zsh_uebersprungen=$((zsh_uebersprungen + 1))
    fi
  fi
  if [ "$code" -ne "$soll" ] || [ -n "$grund" ] || { [ "$soll" -eq 2 ] && ! grep -q BLOCKIERT "$platz/meldung"; }; then
    echo "FEHL $name: Exit $code, erwartet $soll${grund:+ —${grund#,}}"; fehl=$((fehl+1))
  else echo "ok $name: Exit $code"; fi
  PROBE_VORBEREITUNG=""; PROBE_PATH_PUNKT=0; PROBE_ZSH_RC=0; PROBE_ZSH_GRUND=""; PROBE_ARGS=""
}
# Gegenprobe zu N3: Ein freigegebener, aber scheiternder Befehl muss FEHL melden
# (Subshell: der Zaehler fehl bleibt unberuehrt).
n3=$(echt_probe 'scheiternder Commit' 0 'git commit -q -m leer')
case "$n3" in
  "FEHL scheiternder Commit: Exit 0, erwartet 0 — bash: Befehl endete mit"*) echo "ok N3 scheiternder Befehl wird FEHL" ;;
  *) echo "FEHL N3 scheiternder Befehl nicht erkannt: $n3"; fehl=$((fehl+1)) ;;
esac
echt_probe 'F1 git log --output vor add' 2 'git log -1 --format=%B --output=.env; git add .env'
echt_probe 'F2 sort -o hinter git show vor add' 2 'git show HEAD:README.md | sort -o .env; git add .env'
echt_probe 'F1/F2 Filter schreibt hinter add, dann add' 2 'git add a.md | sort -o .env; git add .env'
echt_probe '& ohne Reihenfolge' 2 'git add .env & git log -1 --format=%B --output=.env'
echt_probe '& zwischen zwei add' 2 'git add a.md & git add b.md'
echt_probe '|| zwischen add und commit' 2 'git add a.md || git commit -m x'
echt_probe 'true vor add' 2 'true; git add .env'
echt_probe 'Meldung nennt den Ausweg' 2 'git status; git add a.md'
grep -q 'als eigenen Aufruf ohne vorgeschaltete Befehle' "$platz/meldung" \
  || { echo "FEHL Meldung ohne Ausweg"; fehl=$((fehl+1)); }
# Gegenproben (AK2): Exit 0, der Befehl laeuft hier echt.
echt_probe 'AK2 git add README.md' 0 'git add README.md'
echt_probe 'AK2 add && commit mit $ und ;' 0 "git add a.md && git commit -m 'Fix: Preis \$5; GIT_DIR=x'"
echt_probe 'AK2 commit -F - mit Here-Document' 0 "git commit -q --allow-empty -F - <<'EOF'
Text \$(nicht ausgefuehrt) GIT_DIR=x
EOF"
echt_probe 'AK2 git -C sub add datei' 0 'git -C sub add datei'
echt_probe 'AK2 git status allein' 0 'git status'
echt_probe 'AK2 git log --output allein (keine add/commit-Zeile)' 0 'git log -1 --output=x'
rm -f "$F/x"
# --- Fixrunde 5: Zeichen-Positivliste fuer Pfadwoerter (add/commit-Pfade und -C) ---
# Zulaessig: unquotiert nur A-Z a-z 0-9 . _ / + @ , - und Globs * ? [ ] (breit gemessen),
# oder ganz in EINEM Paar einfacher Quotes mit druckbarem ASCII (woertlich).
# AK1, Exit 2 (darunter die bewussten Fehlalarme a=b.md und notes#1.md):
echt_probe 'F5 ""=.env (Quote-Verkettung vor =)' 2 'git add ""=.env'
echt_probe "F5 ''=git" 2 "git add ''=git"
echt_probe 'F5 a"b" (Quote-Verkettung)' 2 'git add a"b"'
echt_probe 'F5 a=b.md (bewusster Fehlalarm)' 2 'git add a=b.md'
echt_probe 'F5 notes#1.md (bewusster Fehlalarm)' 2 'git add notes#1.md'
echt_probe 'F5 ~/x' 2 'git add ~/x'
# Hinter -- greift nicht glob_frei, sondern allein die Zeichenliste: ~ sperrt auch dort.
echt_probe 'F5 ~ hinter --' 2 'git add -- ~/a.md'
# Mit vorhandener Datei ~x: Nur die Zeichenliste sperrt hier, nicht ein gescheiterter
# Trockenlauf (bash liesse ~x woertlich, zsh bricht ab: kein Benutzer x).
echt_probe 'F5 ~ hinter -- (Datei ~x vorhanden)' 2 'git add -- ~x' '~x'
rm -f "$F/~x" || fixture_fehl 'rm ~x'
echt_probe 'F5 = hinter --' 2 'git add -- a=b.md'
echt_probe 'F5 {a,b}.md' 2 'git add {a,b}.md'
echt_probe "F5 \$'a'" 2 "git add \$'a'"
echt_probe 'F5 -C ""=x' 2 'git -C ""=x add a.md'
echt_probe 'F5 doppelte Quotes im Pfad (bewusster Fehlalarm)' 2 'git add "a.md"'
echt_probe 'F5 Backslash im Pfad' 2 'git add \=x.md'
echt_probe 'F5 Doppelpunkt (Pathspec-Magie)' 2 'git add :/'
# Voraussetzungen echt hergestellt (M5): ausfuehrbare, ignorierte .env und . im PATH. Gaebe
# der Guard frei, staget zsh -f die .env (=.env -> ./.env) und die Probe meldet FEHL.
PROBE_VORBEREITUNG="printf '#!/bin/sh\n' > .env && chmod +x .env && mkdir -p .git/info && printf '.env\n' > .git/info/exclude"
PROBE_PATH_PUNKT=1
echt_probe 'F5 -f ""=.env (ausfuehrbare, ignorierte .env, . im PATH)' 2 'git add -f ""=.env'
echt_probe 'F5 commit -m ohne Wert' 2 'git commit -m'
echt_probe 'F5 Meldung nennt Zeichenliste und Ausweg' 2 'git add a=b.md'
grep -q "ganz in EINEM Paar einfacher Anfuehrungszeichen" "$platz/meldung" \
  || { echo "FEHL Meldung ohne Zeichenliste"; fehl=$((fehl+1)); }
# AK1, Exit 0 (laufen echt):
echt_probe "F5 'a=b.md'" 0 "git add 'a=b.md'"
echt_probe "F5 'notes#1.md'" 0 "git add 'notes#1.md'"
echt_probe "F5 'a b.md'" 0 "git add 'a b.md'"
echt_probe 'F5 src/a-b_c.md' 0 'git add src/a-b_c.md'
echt_probe "F5 '*.md' (woertlich, Pathspec)" 0 "git add '*.md'"
echt_probe 'F5 -- *.md (breit, Glob hinter --)' 0 'git add -- *.md'
echt_probe 'F6 *.md ohne -- (bewusster Fehlalarm)' 2 'git add *.md'
echt_probe "F5 -C 'sub'" 0 "git -C 'sub' add datei"
# zsh ersetzt =x (EQUALS) und bricht ab, wenn es kein Programm x gibt: nichts gestagt,
# kein Commit. Der Guard laesst die Nachricht als Daten durch.
PROBE_ZSH_RC=1; PROBE_ZSH_GRUND='x not found'
echt_probe 'F5 = in der Nachricht ist Daten' 0 'git commit -q --allow-empty -m =x'
# Liegt die Datei .e#nv woertlich vor, stagte bash nur sie, zsh mit EXTENDED_GLOB .env.
echt_probe '# im Wort sperrt (zsh: .e#nv trifft .env)' 2 'git add .e#nv' .e#nv .env
rm -f "$F/.env" "$F/.e#nv"
# Frueher (Mini-Fixrunde 4) einzeln geschlossen, jetzt von der Zeichenliste erfasst.
echt_probe 'N1 git add =.env' 2 'git add =.env'
echt_probe 'N1 commit -- =.env' 2 'git commit -m x -- =.env'
echt_probe 'N1 git -C =x' 2 'git -C =sub add datei'

# --- Expansionsinventar (Soll 2): je Expansionsart eine Probe in einem add-Pfadwort ---
# Quelle je Zeile: Man-Page und Abschnitt (zshexpn(1), zshmisc(1), bash(1)).
# zshexpn HISTORY EXPANSION · bash HISTORY EXPANSION
echt_probe 'Inventar History !' 2 'git add !x'
# zshmisc ALIASING (alias -g) · bash ALIASES: GRENZE, nicht erkennbar. Ein globales
# zsh-Alias ersetzt jedes unquotierte Wort; der Guard kennt die Aliase der Sitzung nicht.
echt_probe 'Inventar Alias (Grenze: unquotiertes Wort passiert)' 0 'git add a.md'
# zshexpn PROCESS SUBSTITUTION · bash Process Substitution
echt_probe 'Inventar Prozesssubstitution <()' 2 'git add <(cat a.md)'
echt_probe 'Inventar Prozesssubstitution =() (zsh)' 2 'git add =(cat a.md)'
# zshexpn PARAMETER EXPANSION · bash Parameter Expansion
echt_probe 'Inventar Parameter $x' 2 'git add $x'
echt_probe 'Inventar Parameter ${x}' 2 'git add ${x}'
# zshexpn COMMAND SUBSTITUTION · bash Command Substitution
echt_probe 'Inventar Command $()' 2 'git add $(echo a.md)'
echt_probe 'Inventar Command Backtick' 2 'git add `echo a.md`'
# zshexpn ARITHMETIC EXPANSION · bash Arithmetic Expansion
echt_probe 'Inventar Arithmetik' 2 'git add $((1)).md'
# zshexpn BRACE EXPANSION · bash Brace Expansion
echt_probe 'Inventar Brace Liste' 2 'git add {a,b}.md'
echt_probe 'Inventar Brace Folge' 2 'git add {1..3}.md'
# zshexpn FILENAME EXPANSION (Tilde) · bash Tilde Expansion
echt_probe 'Inventar Tilde ~' 2 'git add ~/a.md'
echt_probe 'Inventar Tilde ~+' 2 'git add ~+/a.md'
# zshexpn FILENAME EXPANSION (= expansion)
echt_probe 'Inventar = am Wortanfang' 2 'git add =git'
echt_probe 'Inventar = nach Quote-Verkettung' 2 "git add ''=git"
# zshexpn FILENAME GENERATION · bash Pathname Expansion: zugelassen, breit gemessen
echt_probe 'Inventar Glob * (breit, hinter --)' 0 'git add -- *.md'
# zshexpn FILENAME GENERATION, Glob Qualifiers
echt_probe 'Inventar Glob-Qualifier (zsh)' 2 'git add *(.)'
# zshexpn FILENAME GENERATION, extendedglob: ^ ~ #
echt_probe 'Inventar extendedglob ^' 2 'git add ^a.md'
echt_probe 'Inventar extendedglob ~' 2 'git add a~b.md'
echt_probe 'Inventar extendedglob #' 2 'git add a#.md'
# bash Pathname Expansion, extglob @( ) / zsh KSH_GLOB
echt_probe 'Inventar extglob @()' 2 'git add @(a).md'
# bash QUOTING: ANSI-C $'…' und Locale $"…"
echt_probe "Inventar ANSI-C \$'…'" 2 "git add \$'a.md'"
echt_probe 'Inventar Locale $"…"' 2 'git add $"a.md"'

# --- Fixrunde 6: Befunde der Vollpruefung @924d7a2 ---
# H1 Here-Document-Begrenzer als Positivliste: genau <<'WORT', WORT aus A-Z und _,
# danach Leerzeichen/Tab/Zeilenende. Bei 'EOF'#x endet das Dokument fuer die Shell erst
# an EOF#x; die git add-Zeile dazwischen liefe. Voraussetzung echt: .env liegt bereit.
PROBE_VORBEREITUNG="printf 'x\n' > .env"
echt_probe 'H1 Begrenzer mit angehaengtem #x' 2 "git commit -q --allow-empty -F - <<'EOF'#x
EOF#x
git add .env
EOF"
echt_probe 'H1 Begrenzer klein' 2 "git commit -q --allow-empty -F - <<'eof'
x
eof"
echt_probe 'H1 Begrenzer mit Ziffer' 2 "git commit -q --allow-empty -F - <<'EOF1'
x
EOF1"
echt_probe 'H1 Begrenzer unquotiert' 2 "git commit -q --allow-empty -F - <<EOF
x
EOF"
echt_probe 'H1 Begrenzer in cat-Form klein' 2 "git commit -q --allow-empty -m \"\$(cat <<'Eof'
x
Eof
)\""
echt_probe 'H1 Gegenprobe Begrenzer, dann Kommentar' 0 "git commit -q --allow-empty -F - <<'EOF' # Kommentar
x
EOF"
echt_probe 'H1 Gegenprobe --file=- mit Here-Document' 0 "git commit -q --allow-empty --file=- <<'END_TEXT'
x
END_TEXT"
# H2 Globs nur hinter --: Mit einer Datei namens -f wird aus git add * .env ein
# git add -f … .env, die ignorierte .env waere gestagt. Voraussetzungen echt hergestellt.
PROBE_VORBEREITUNG="printf 'x\n' > .env && mkdir -p .git/info && printf '.env\n' > .git/info/exclude"
echt_probe 'H2 Glob vor -- (Datei -f, ignorierte .env)' 2 'git add * .env' -f
rm -f -- "$F/-f" || fixture_fehl 'rm -f'
echt_probe 'H2 Glob als Nachricht (-m *)' 2 'git commit -m *'
echt_probe 'H2 Glob als -C-Ziel' 2 'git -C * add datei'
echt_probe 'H2 extendedglob # hinter --' 2 'git commit -m x -- a#'
echt_probe 'H2 Gegenprobe Glob hinter --' 0 'git add -- *.md'
# H3 Interaktive Modi koennen Unverfolgtes stagen: sperren.
echt_probe 'H3 commit --interactive' 2 'git commit --interactive -m x'
echt_probe 'H3 commit -p' 2 'git commit -p -m x'
echt_probe 'H3 commit --patch' 2 'git commit --patch -m x'
echt_probe 'H3 add -i' 2 'git add -i'
echt_probe 'H3 add -p' 2 'git add -p'
echt_probe 'H3 add -e' 2 'git add -e'
echt_probe 'H3 add --edit' 2 'git add --edit'
# H4 Dateiinhalt in der Commit-Nachricht: -F/--file nur mit -, kein -t/--template.
echt_probe 'H4 commit -F .env' 2 'git commit -F .env'
echt_probe 'H4 commit --file=.env' 2 'git commit --file=.env'
echt_probe 'H4 commit --file .env' 2 'git commit --file .env'
echt_probe 'H4 commit -Fdatei' 2 'git commit -Fdatei'
echt_probe 'H4 commit --template=.env' 2 'git commit --template=.env -m x'
echt_probe 'H4 commit -t' 2 'git commit -t datei -m x'
# -F mit Datei UND einem Here-Document im Abschnitt: N-L1 greift hier nicht, nur H4.
PROBE_VORBEREITUNG="printf 'GEHEIM=1\n' > .env"
echt_probe 'H4 -F .env mit Here-Document' 2 "git commit -q --allow-empty -F .env <<'EOF'
x
EOF"
probe 'H4 Gegenprobe commit -m x' 0 "$F" 'git commit -m x'
# M2 Ganz einfach quotierte Pfade mit druckbarem ASCII: woertlich, also zulaessig.
echt_probe "M2 'a\$b.md'" 0 "git add 'a\$b.md'" 'a$b.md'
echt_probe "M2 'a(b).md'" 0 "git add 'a(b).md'" 'a(b).md'
echt_probe "M2 'a\\b.md'" 0 "git add 'a\\b.md'" 'a\b.md'
# Niedrig: Pathspec-Magie auch in Anfuehrungszeichen.
echt_probe "Pathspec-Magie ':/' quotiert" 2 "git add ':/'"
# M1 Messfehler fail-closed: Index kaputt, Trockenlauf und Status scheitern.
K="$platz/kaputt-index"
iso git init -q --template= "$K" && printf 'kaputt' > "$K/.git/index" || fixture_fehl 'kaputter Index'
probe 'M1 Messung scheitert (Hook)' 2 "$K" 'git add a.md'
grep -q 'Messung gescheitert' "$platz/meldung" || { echo "FEHL M1 Meldung ohne Grund"; fehl=$((fehl+1)); }
(cd "$K" && iso "$GUARD" --staged >/dev/null 2>"$platz/meldung"); code=$?
if [ "$code" -eq 2 ] && grep -q 'Messung gescheitert' "$platz/meldung"; then echo "ok M1 Messung scheitert (--staged): Exit 2"
else echo "FEHL M1 Messung scheitert (--staged): Exit $code, erwartet 2"; fehl=$((fehl+1)); fi
# M4 Letzte Zeile der Musterdatei ohne LF wird gelesen.
M="$platz/muster-ohne-lf"
iso git init -q --template= "$M" && printf 'geheim.txt' > "$M/.geschuetzte-pfade" \
  && touch "$M/geheim.txt" || fixture_fehl 'Musterdatei ohne LF'
probe 'M4 letzte Musterzeile ohne LF' 2 "$M" 'git add geheim.txt'
# --- Fixrunde 7: Codex-Vollpruefung @cb8ff06 ---
# N-H1 Ebenenwechsel: $, Backtick, Backslash, ! nur in einfachen Quotes, in JEDEM Wort.
# Echte Wirkung: Mit den Positionsparametern (x, -a) wird aus -m "$@" ein -m x -a, das die
# verfolgte .env (intent-to-add) mitcommittet. Der Guard sah nur einen Nachrichtenwert.
PROBE_VORBEREITUNG="printf 'GEHEIM=1\n' > .env && git add -N .env"
PROBE_ARGS="x -a"
echt_probe 'N-H1 -m "$@"' 2 'git commit -q -m "$@"'
PROBE_VORBEREITUNG="printf 'GEHEIM=1\n' > .env && git add -N .env"
PROBE_ARGS="x -a"
echt_probe 'N-H1 --message="$@"' 2 'git commit -q --message="$@"'
PROBE_VORBEREITUNG="printf 'GEHEIM=1\n' > .env && git add -N .env"
PROBE_ARGS="x -a"
echt_probe 'N-H1 -m"$@"' 2 'git commit -q -m"$@"'
echt_probe 'N-H1 "${a[@]}"' 2 'git commit -m "${a[@]}"'
echt_probe 'N-H1 ! in doppelten Quotes' 2 'git commit -m "Ausruf!"'
echt_probe 'N-H1 Backslash in doppelten Quotes' 2 'git commit -m "a\"b"'
echt_probe "N-H1 Gegenprobe \$ in einfachen Quotes" 0 "git commit -q --allow-empty -m 'Preis \$5!'"
echt_probe 'N-H1 Gegenprobe doppelte Quotes ohne Sonderzeichen' 0 'git commit -q --allow-empty -m "Text ohne Sonderzeichen"'
# N-H2 Kein Status-Rueckfall: Trockenlauf scheitert (fehlender Pfad) -> Sperre, auch wenn
# git status nichts zeigt (ignorierte .env und add -f).
PROBE_VORBEREITUNG="printf 'x\n' > .env && mkdir -p .git/info && printf '.env\n' > .git/info/exclude"
echt_probe 'N-H2 add -f mit fehlendem Pfad (ignorierte .env)' 2 'git add -f .env fehlt.md'
grep -q 'Messung gescheitert (Trockenlauf)' "$platz/meldung" \
  || { echo "FEHL N-H2 Meldung ohne Grund Trockenlauf"; fehl=$((fehl+1)); }
# LF im Pfad: git add --dry-run gibt den Pfad roh ueber zwei Zeilen aus. Der Guard liest
# streng und sperrt. Echte Wirkung ohne Sperre: dir<LF>x/.env im Index.
LF_DIR="$(printf 'dir\nx')"
PROBE_VORBEREITUNG="mkdir -p \"\$(printf 'dir\\nx')\" && printf 'x\\n' > \"\$(printf 'dir\\nx')/.env\""
echt_probe 'LF im Pfad (dir<LF>x/.env, git add -A)' 2 'git add -A'
grep -q 'nicht eindeutig lesbar' "$platz/meldung" \
  || { echo "FEHL LF-Pfad ohne Grund"; fehl=$((fehl+1)); }
rm -rf "$F/$LF_DIR" || fixture_fehl 'rm LF-Ordner'
# N-L1 -F - nur mit Here-Document im selben Abschnitt.
echt_probe 'N-L1 -F - ohne Here-Document' 2 'git commit -F -'
echt_probe 'N-L1 --file=- ohne Here-Document' 2 'git commit --file=-'
echt_probe 'N-L1 -F- ohne Here-Document' 2 'git commit -F-'
# N-M1 Gegenprobe zur Wirkungskontrolle: .env liegt in HEAD (nicht mehr im Diff) -> Grund.
W1="$platz/wirkung"
iso git init -q --template= "$W1" && printf 'x\n' > "$W1/.env" && iso git -C "$W1" add .env \
  && iso git -C "$W1" commit -q -m w || fixture_fehl 'Wirkungs-Repo'
grund=""; index_pruefen "$W1" probe
case "$grund" in
  *"in HEAD"*) echo "ok N-M1 .env in HEAD erkannt" ;;
  *) echo "FEHL N-M1 .env in HEAD nicht erkannt: $grund"; fehl=$((fehl+1)) ;;
esac
# N-M3 --staged: Exit 0 nur bei eindeutig "kein Repo"; ein kaputter gitdir-Verweis sperrt.
# Suchgrenze ist der Testordner: Liegt TMPDIR auf einem eigenen Dateisystem, meldet git sonst
# "(or any parent up to mount point …)" statt der Fassung, die der Guard erkennt.
R0="$platz/kein-repo"; mkdir -p "$R0" || fixture_fehl 'kein-repo'
(cd "$R0" && GIT_CEILING_DIRECTORIES="$platz" iso "$GUARD" --staged >/dev/null 2>"$platz/meldung"); code=$?
[ "$code" -eq 0 ] && echo "ok N-M3 kein Repo (--staged): Exit 0" \
  || { echo "FEHL N-M3 kein Repo (--staged): Exit $code, erwartet 0"; fehl=$((fehl+1)); }
R1="$platz/gitdir-kaputt"; mkdir -p "$R1" && printf 'gitdir: %s\n' "$platz/gibt-es-nicht" > "$R1/.git" \
  || fixture_fehl 'gitdir-kaputt'
(cd "$R1" && iso "$GUARD" --staged >/dev/null 2>"$platz/meldung"); code=$?
if [ "$code" -eq 2 ] && grep -q 'Messung gescheitert (git rev-parse)' "$platz/meldung"; then
  echo "ok N-M3 kaputter gitdir-Verweis (--staged): Exit 2"
else echo "FEHL N-M3 kaputter gitdir-Verweis (--staged): Exit $code, erwartet 2"; fehl=$((fehl+1)); fi
# N-M4 Musterdatei vorhanden, aber nicht lesbar -> Sperre statt Vorgaben.
if [ "$(id -u)" -eq 0 ]; then
  echo "uebersprungen: N-M4 (als root ist chmod 000 lesbar)"
else
  M4="$platz/muster-unlesbar"
  iso git init -q --template= "$M4" && printf 'geheim.txt\n' > "$M4/.geschuetzte-pfade" \
    && touch "$M4/geheim.txt" && chmod 000 "$M4/.geschuetzte-pfade" || fixture_fehl 'Muster unlesbar'
  probe 'N-M4 Musterdatei unlesbar' 2 "$M4" 'git add geheim.txt'
  grep -q 'Schutzmuster nicht lesbar' "$platz/meldung" \
    || { echo "FEHL N-M4 Meldung ohne Grund"; fehl=$((fehl+1)); }
  chmod 644 "$M4/.geschuetzte-pfade"
fi

# --- Fixrunde 8: Codex-Vollpruefung @d39726f ---
# R-H1 (AK1): Das Here-Document-Wort war ganz befreit; mit "$@" (Positionsparameter x -a)
# wurde daraus -m xx -a, die verfolgte .env (intent-to-add) landete im Commit. Gaebe der
# Guard frei, laeuft der Befehl unter bash UND zsh -f, und index_pruefen meldet .env in HEAD.
PROBE_VORBEREITUNG="printf 'GEHEIM=1\n' > .env && git add -N .env"
PROBE_ARGS="x -a"
echt_probe 'R-H1 Here-Document plus "$@"' 2 "git commit -q -m \"\$(cat <<'EOF'
x
EOF
)\"\"\$@\""
echt_probe 'R-H1 -m mit cat-Here-Document allein' 2 "git commit -q --allow-empty -m \"\$(cat <<'EOF'
Titel
EOF
)\""
grep -qF "git commit -F - <<'EOF'" "$platz/meldung" \
  || { echo "FEHL R-H1 Meldung nennt -F - nicht"; fehl=$((fehl+1)); }
# Ausweg -F -: frei, und der Text wird nie zu Argumenten (Annahme des Auftrags, hier belegt).
# Positionsparameter x -a, im Text "$@" und $(…). Kaeme -a als Argument an, laege die
# geaenderte, verfolgte README.md im Commit. Ausgefuehrt unter bash UND zsh -f, je in einer
# Kopie der Fixture; danach muss README.md noch geaendert sein und der Text woertlich in der
# Nachricht stehen.
befehl_f="git commit -q --allow-empty -F - <<'EOF'
Titel \"\$@\" \$(echo y)
EOF"
probe 'R-H1 Ausweg -F - mit "$@" im Text (Guard)' 0 "$F" "$befehl_f"
PROBE_ARGS="x -a"
for shell in /bin/bash "$ZSH"; do
  [ -n "$shell" ] || { echo "uebersprungen: R-H1 -F - unter zsh (zsh fehlt)"; continue; }
  A="$platz/fminus"; rm -rf "$A" && cp -R "$F" "$A" && printf 'neu\n' >> "$A/README.md" \
    || fixture_fehl "Kopie fuer -F - ($shell)"
  if [ "$shell" = /bin/bash ]; then lauf_in "$A" "$befehl_f" fminus /bin/bash; else lauf_in "$A" "$befehl_f" fminus "$shell" -f; fi
  lauf=$?
  nachricht=$(iso git -C "$A" log -1 --format=%B 2>&1)
  iso git -C "$A" diff --quiet HEAD -- README.md; readme=$?
  if [ "$lauf" -eq 0 ] && [ "$nachricht" = 'Titel "$@" $(echo y)' ] && [ "$readme" -eq 1 ]; then
    echo "ok R-H1 -F - unter ${shell##*/}: Text woertlich, kein -a angekommen"
  else echo "FEHL R-H1 -F - unter ${shell##*/}: Exit $lauf, README-Diff $readme, Nachricht '$nachricht'"; fehl=$((fehl+1)); fi
  rm -rf "$A"
done
PROBE_ARGS=""
# R-H2 (AK2): --staged mit Typwechsel. In HEAD ist .env ein Symlink, im Index eine
# regulaere Datei mit Geheimnis (Status T). --diff-filter=ACMR liess sie aus.
T2="$platz/typwechsel"
iso git init -q --template= "$T2" && printf '.env\n' > "$T2/.geschuetzte-pfade" \
  && ln -s README.md "$T2/.env" && iso git -C "$T2" add .env .geschuetzte-pfade \
  && iso git -C "$T2" commit -q -m symlink && rm "$T2/.env" && printf 'GEHEIM=1\n' > "$T2/.env" \
  && iso git -C "$T2" add .env || fixture_fehl 'Typwechsel-Repo'
status_t=$(iso git -C "$T2" diff --cached --name-status 2>&1)
[ "$status_t" = "T	.env" ] || fixture_fehl "Typwechsel nicht hergestellt: $status_t"
(cd "$T2" && iso "$GUARD" --staged >/dev/null 2>"$platz/meldung"); code=$?
if [ "$code" -eq 2 ] && grep -q 'geschuetzte Datei im Index' "$platz/meldung"; then
  echo "ok R-H2 --staged mit Typwechsel (Symlink -> Datei): Exit 2"
else echo "FEHL R-H2 --staged mit Typwechsel: Exit $code, erwartet 2"; fehl=$((fehl+1)); fi
# R-M1 (AK3): HEAD-Pruefung. Ein simulierter Exit 128 von rev-parse ist ein Grund ...
# (Ersatz fuer iso; bash 3.2 liest case-Muster mit ) in $( ) nicht, daher eigene Funktion.)
iso_rev_parse_128() {
  case " $* " in *" rev-parse "*) return 128 ;; esac
  env $ISOLIERT "$@"
}
grund=$(iso() { iso_rev_parse_128 "$@"; }; grund=""; index_pruefen "$W1" probe; printf '%s' "$grund")
case "$grund" in
  *"HEAD-Pruefung scheiterte (Exit 128)"*) echo "ok R-M1 rev-parse Exit 128 ergibt FEHL-Grund" ;;
  *) echo "FEHL R-M1 rev-parse Exit 128 nicht erkannt: '$grund'"; fehl=$((fehl+1)) ;;
esac
# ... "kein HEAD" (Repo ohne Commit) dagegen nicht.
W0="$platz/ohne-commit"
iso git init -q --template= "$W0" || fixture_fehl 'Repo ohne Commit'
grund=""; index_pruefen "$W0" probe
[ -z "$grund" ] && echo "ok R-M1 kein HEAD ist kein Fehler" \
  || { echo "FEHL R-M1 kein HEAD als Fehler gemeldet: $grund"; fehl=$((fehl+1)); }

# zsh-Laeufe sichtbar machen (M5).
if [ -n "$ZSH" ]; then echo "ok zsh-Laeufe aktiv: $ZSH ($("$ZSH" --version 2>/dev/null))"
else echo "uebersprungen: zsh fehlt, $zsh_uebersprungen freigegebene Befehle nur unter bash ausgefuehrt"; fi
echt_probe 'P28 Abschnitt nur aus Umleitung' 2 'git add a.md; >/dev/null'
echt_probe 'P28 Umleitung am add bleibt erlaubt' 0 'git add a.md 2>/dev/null'
echt_probe 'kontext_fehler nennt den Ausweg' 2 'git -C fehlt add a.md'
grep -q 'vorhandenen, woertlichen Verzeichnis' "$platz/meldung" \
  || { echo "FEHL kontext_fehler ohne Ausweg"; fehl=$((fehl+1)); }

echo "Indexe nach jeder Probe leer und ohne Indexdatei; Fehler: $fehl"
[ "$fehl" -eq 0 ]
