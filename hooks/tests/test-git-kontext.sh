#!/usr/bin/env bash
# Zwei unabhaengige Repos; dort rufen alle Proben nur den Guard auf. Nur die Fixture
# "frisch" (Fixrunde 3, unten) fuehrt freigegebene Befehle echt aus.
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
probe() {
  local name="$1" soll="$2" ort="$3" befehl="$4" code index
  jq -n --arg cwd "$ort" --arg command "$befehl" '{cwd:$cwd,tool_input:{command:$command}}' |
    "$GUARD" >/dev/null 2>"$platz/meldung"
  code=$?
  if [ "$code" -ne "$soll" ] || { [ "$soll" -eq 2 ] && ! grep -q BLOCKIERT "$platz/meldung"; }; then
    echo "FEHL $name: Exit $code, erwartet $soll"; fehl=$((fehl+1))
  else echo "ok $name: Exit $code"; fi
  for index in start ziel; do
    if [ -n "$(git -C "$platz/$index" ls-files --stage)" ] || [ -e "$platz/$index/.git/index" ]; then
      echo "FEHL Index $index veraendert"; fehl=$((fehl+1))
    fi
  done
}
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
probe 'Kontextwort nach Unterbefehl' 0 "$platz/start" 'git commit -m "$m" -- -C'
probe 'Kontextwort nach Unterbefehl mit globaler Option' 2 "$platz/start" 'git --no-pager commit -m "$m" -- -C'
probe 'Zielmuster gilt' 2 "$platz/start" "git -C '$platz/ziel' add ziel.dat"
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
probe 'logisches cwd mit ..' 2 "$platz/start/ext" 'git -C .. add .env'
probe 'git-dir/work-tree getrennt' 2 "$platz/start" "git --git-dir '$platz/ziel/.git' --work-tree '$platz/ziel' add .env"
probe 'relative Kontextoptionen nach -C' 2 "$platz/start" 'git --git-dir=.git --work-tree=. -C ../ziel add .env'
probe 'git-dir/work-tree harmlos' 2 "$platz/start" 'git -C ../ziel --git-dir=.git --work-tree=. add start.dat'
probe 'git-dir fehlt' 2 "$platz/start" 'git --git-dir=../fehlt --work-tree=../ziel add .env'
# Fixrunde 2 zu #26: Positivliste. Alle Beispiele aus beiden Codex-Berichten.
probe 'B4 Kommentar' 0 "$platz/start" 'git add ext # Beispiel GIT_DIR=x'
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
probe 'N5 Pfad namens git nach --' 0 "$platz/start" 'git commit -m GIT_DIR=x -- git'
probe 'N6 Kette mit GIT_D\IR in einfachen Quotes (bewusst: zusammengesetzt)' 2 "$platz/start" "true && git commit -m 'GIT_D\\IR=x'"
probe 'N6 einzeln' 0 "$platz/start" "git commit -m 'GIT_D\\IR=x'"
# Gegenproben (AK2).
probe 'AK2 git status' 0 "$platz/ziel" 'git status'
probe 'AK2 add harmlos' 0 "$platz/ziel" 'git add start.dat'
probe 'AK2 Nachricht mit $ und ;' 0 "$platz/ziel" 'git commit -m "Fix: Preis $5; GIT_DIR=x"'
probe 'AK2 Nachricht, dann Pfad' 0 "$platz/start" "git commit -m 'a' -- datei"
probe 'AK2 -C Unterordner' 0 "$platz/ziel" 'git -C sub add .'
# Was die Positivliste erlaubt.
probe 'Nachricht per cat-Here-Document' 0 "$platz/ziel" "git commit -m \"\$(cat <<'EOF'
Titel (Klammer) \"Zitat\" \$HOME \`x\` GIT_DIR=x

Co-Authored-By: Beispiel <b@example.invalid>
EOF
)\""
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
probe 'Kette: zwei Ziele, beide harmlos' 0 "$platz/start" "git -C '$B' add start.dat && git add datei"
probe 'Lesender git-Befehl in Pipe' 0 "$platz/start" 'git log --oneline | grep -c commit'

# --- Fixrunde 3 (Codex @94ef6ed F1/F2): Vorgaenger schreiben erst NACH der Messung ---
# Eigene Fixture, in der .env vor dem Lauf FEHLT. echt_probe fuehrt den Befehl hier
# tatsaechlich aus, aber nur, wenn der Guard ihn freigibt, und prueft danach den Index.
# So wird der Pfad sichtbar, den Codex nur simulieren konnte: Guard 0, danach .env gestagt.
F="$platz/frisch"
# Ohne globale Konfiguration, Vorlagen und Hooks des Rechners (sonst liefe z. B. ein
# globaler pre-commit mit, den init.templateDir in .git/hooks kopiert).
ISOLIERT="GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_AUTHOR_NAME=Probe GIT_AUTHOR_EMAIL=probe@example.invalid GIT_COMMITTER_NAME=Probe GIT_COMMITTER_EMAIL=probe@example.invalid"
env $ISOLIERT git init -q "$F"
printf '.env\n' > "$F/.geschuetzte-pfade"
printf 'Liesmich\n' > "$F/README.md"
mkdir -p "$F/sub"; touch "$F/a.md" "$F/b.md" "$F/sub/datei" "$F/notes#1.md"
git -C "$F" add README.md .geschuetzte-pfade
env $ISOLIERT git -C "$F" commit -q -m Start
echt_probe() {
  local name="$1" soll="$2" befehl="$3" code gestagt
  rm -f "$F/.env"; git -C "$F" reset -q
  jq -n --arg cwd "$F" --arg command "$befehl" '{cwd:$cwd,tool_input:{command:$command}}' |
    "$GUARD" >/dev/null 2>"$platz/meldung"
  code=$?
  gestagt=""
  if [ "$code" -eq 0 ]; then
    (cd "$F" && env $ISOLIERT /bin/bash -c "$befehl" >/dev/null 2>&1)
    git -C "$F" diff --cached --name-only | grep -qx '.env' && gestagt=" — .env danach im Index"
  fi
  if [ "$code" -ne "$soll" ] || [ -n "$gestagt" ] || { [ "$soll" -eq 2 ] && ! grep -q BLOCKIERT "$platz/meldung"; }; then
    echo "FEHL $name: Exit $code, erwartet $soll$gestagt"; fehl=$((fehl+1))
  else echo "ok $name: Exit $code"; fi
}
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
echt_probe 'AK2 add && commit mit $ und ;' 0 'git add a.md && git commit -m "Fix: Preis $5; GIT_DIR=x"'
echt_probe 'AK2 commit -F - mit Here-Document' 0 "git commit -q --allow-empty -F - <<'EOF'
Text \$(nicht ausgefuehrt) GIT_DIR=x
EOF"
echt_probe 'AK2 git -C sub add datei' 0 'git -C sub add datei'
echt_probe 'AK2 git status allein' 0 'git status'
echt_probe 'AK2 git log --output allein (keine add/commit-Zeile)' 0 'git log -1 --output=x'
rm -f "$F/x"
# Mittel #: mitten im Wort kein Kommentar. Unter zsh mit EXTENDED_GLOB ist # aber ein
# Musterzeichen (.e#nv trifft .env) — deshalb breit gemessen wie ein Glob.
echt_probe '# im Dateinamen' 0 'git add notes#1.md'
# Liegt die Datei .e#nv woertlich vor, waere eine gezielte Messung "gruen" (bash stagt
# nur sie); zsh mit EXTENDED_GLOB stagte .env. Die breite Messung sieht .env.
touch "$F/.e#nv" "$F/.env"
probe '# im Wort breit gemessen (zsh: .e#nv trifft .env)' 2 "$F" 'git add .e#nv'
rm -f "$F/.env" "$F/.e#nv"

echo "Indexe nach jeder Probe leer und ohne Indexdatei; Fehler: $fehl"
[ "$fehl" -eq 0 ]
