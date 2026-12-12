#!/usr/bin/env bash
# Rot-Beweis fuer die Guard-Testsuite.
#
# Eine Suite, die gruen ist, beweist nur etwas, wenn sie auch rot werden kann.
# Dieses Skript baut absichtlich kaputte Fassungen des Guards ("Mutanten") und
# laesst die Suite gegen jede laufen. Jede Mutante muss mindestens einen
# Testfall rot machen. Bleibt die Suite bei einer Mutante gruen, hat sie an
# dieser Stelle einen blinden Fleck — dann fehlt ein Testfall, nicht ein Fix.
#
# Die Mutanten sind keine Zufallsauswahl: Jede ist der Rueckfall auf einen
# Fehler, den der Guard tatsaechlich einmal hatte oder haben koennte.
#
# Aufruf:  hooks/tests/rot-beweis.sh

set -uo pipefail
hier="$(cd "$(dirname "$0")" && pwd)"
original="$hier/../guard-geschuetzte-daten.sh"
suite="$hier/test-guard.sh"
werkstatt=$(mktemp -d)
trap 'rm -rf "$werkstatt"' EXIT
erkannt=0; blind=0

# Vorbedingung: Gegen das Original muss die Suite gruen sein. Sonst beweist
# ein Rot gegen die Mutanten nichts — es waere ohnehin rot.
if ! "$suite" >/dev/null 2>&1; then
  echo "Abbruch: Die Suite ist schon gegen den unveraenderten Guard rot."
  exit 1
fi

mutante() { # name  awk-programm
  local name="$1" programm="$2" datei
  datei="$werkstatt/$(printf '%s' "$name" | tr -c 'a-z0-9' '_').sh"
  awk "$programm" "$original" > "$datei"
  if ! bash -n "$datei"; then
    printf '  ????  %s: Mutante syntaktisch ungueltig\n' "$name"
    blind=$((blind+1)); return
  fi
  chmod +x "$datei"
  if cmp -s "$datei" "$original"; then
    printf '  ????  %-44s Mutation hat nichts geaendert — Mutante pruefen\n' "$name"
    blind=$((blind+1)); return
  fi
  if GUARD="$datei" "$suite" >/dev/null 2>&1; then
    printf '  BLIND %-44s Suite bleibt gruen\n' "$name"; blind=$((blind+1))
  else
    printf '  rot   %-44s erkannt\n' "$name"; erkannt=$((erkannt+1))
  fi
}

# Ersatzzeilen mit Anfuehrungszeichen stehen in Dateien; das awk-Programm liest sie.
export ERSATZ_DIR="$werkstatt"
ersatz() { cat > "$werkstatt/$1"; }   # ersatz <name> <<'EOF' … EOF
ersetze() { printf '/%s/{while ((getline l < (ENVIRON["ERSATZ_DIR"] "/%s")) > 0) print l; next} {print}' "$1" "$2"; }

ersatz ansi1 <<'EOF'
ohne_einfache=$(printf '%s' "$zeile" | sed "s/[$]*'[^']*'//g")
EOF
ersatz ansi2 <<'EOF'
ROH_SPERRE='GIT_|--split-string|(^|[^A-Za-z0-9_])eval([^A-Za-z0-9_]|$)|(^|[^A-Za-z0-9_])env[[:space:]]+(-[^[:space:]]*[[:space:]]+)*-[A-Za-z]*S|[(){}`]|\$\('
EOF
ersatz heredoc <<'EOF'
  case "$t" in *$'\n'"$d"$'\n'*) nach="${t##*$'\n'"$d"$'\n'}" ;; *) return 1 ;; esac
EOF
ersatz vorsatz <<'EOF'
  n=${#w[@]}
  while [ "$n" -gt 0 ] && [ "${w[0]}" != git ]; do w=("${w[@]:1}"); f=("${f[@]:1}"); n=${#w[@]}; done
EOF
ersatz vorgaenger <<'EOF'
      case "${abschn_u[$k]}" in add | commit | '' | '|filter' | git) ;; *) case "$OHNE_STAGE" in *" ${abschn_u[$k]} "*) ;; *) return 1 ;; esac ;; esac
EOF
ersatz filterabschnitt <<'EOF'
      case "${abschn_u[$k]}" in add | commit | '' | '|filter') ;; *) return 1 ;; esac
EOF
ersatz undop <<'EOF'
STAGE_OPS=" && ; NL & "
EOF
ersatz filterop <<'EOF'
STAGE_OPS=" && ; NL | "
EOF
ersatz zeichen_gleich <<'EOF'
PFAD_ZEICHEN='][ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._/+@,*?=-'
EOF
ersatz zeichen_tilde <<'EOF'
PFAD_ZEICHEN='][ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._/+@,*?~-'
EOF
ersatz verkettung <<'EOF'
  local r="${rw[$1]}" innen; r="${r//\"/}"
EOF
ersatz hd_nachsatz <<'EOF'
      case "$teil" in "$d'"*) ;; *) return 1 ;; esac
EOF
ersatz glob_offen <<'EOF'
  :
EOF

echo "Mutanten gegen die Suite:"
# 1. Der Guard laesst alles durch (z. B. versehentlich auskommentiert).
mutante "laesst alles durch" 'NR==2{print "exit 0"} {print}'
# 2. Der Guard blockt alles (z. B. Muster zu breit) — wird in der Praxis abgeschaltet.
mutante "blockt alles" 'NR==2{print "exit 2"} {print}'
# 3. Fail-open: ohne jq still durchlassen statt blocken (frueheres Verhalten).
mutante "ohne jq still durchlassen" '/jq --version/{f=1} f && /exit 2/{sub(/exit 2/,"exit 0"); f=0} {print}'
# 4. git commit -a wird nicht mehr als Stage-Befehl erkannt (frueherer Stand).
mutante "commit -a nicht erkannt" '{sub(/^            a\) alle=1 ;;/, "            a) ;;")} {print}'
# 5. Schaetzen statt messen: --dry-run faellt weg, Rueckfall auf git status.
mutante "schaetzt mit git status" '{gsub(/roh=\$\(git -C "\$wurzel" add -(u|A) --dry-run[^)]*\); rc=\$\?/, "roh=; rc=1")} {print}'
# 6. Pre-commit-Modus sieht den Index nicht (liest eine leere Kandidatenliste).
mutante "--staged sieht den Index nicht" '{sub(/git diff --cached --name-only -z --diff-filter=ACMR/, "true")} {print}'
# 7. Musterdatei unter .codex/ wird uebersehen (nur .claude/ gelesen).
mutante ".codex-Musterdatei uebersehen" '{sub(/ \.codex\/geschuetzte-pfade/, "")} {print}'
# 8. Alter Messweg: gezieltes git add misst wieder alles mit -A (Fehlalarm
#    bei harmlosem Pfad neben unverfolgter .env).
mutante "gezieltes add misst mit -A" '/add --dry-run \$\{mess_optionen/{print "    roh=$(git -C \"$wurzel\" add -A --dry-run 2>/dev/null); rc=$?"; next} {print}'
# 9. Positivliste sperrt nicht: Was nicht einfach ist, laeuft durch.
mutante "Positivliste sperrt nicht" '/^positivliste_sperre\(\) \{$/{print; print "  exit 0"; next} {print}'
# 10. git -C wird gelesen, aber im cwd gemessen statt im Ziel.
mutante "git -C misst im cwd" '{sub(/a_ort="\$ziel"; mit_c=1/, "mit_c=1")} {print}'
# 11. git commit mit Pfadangaben stagt nichts (fruehere Annahme).
mutante "commit-Pfade nicht gemessen" '{sub(/then mess_optionen\+=\(-u\); a_messart=gezielt/, "then a_messart=keine")} {print}'
# 12. Nach git -C gilt "." nicht als gezielt messbar (Fehlalarm bei git -C sub add .
#     neben einer .env im Stamm).
mutante "git -C sub add . misst breit" '{sub(/\.\) \[ "\$mit_c" -eq 1 \] && return 0; return 1 ;;/, ".) return 1 ;;")} {print}'
# 13. Relativer -C-Pfad gegen das Hook-Verzeichnis statt gegen cwd aufgeloest.
mutante "git -C relativ zum Hook statt cwd" '{sub(/\*\) ziel="\$a_ort\/\$ziel" ;;/, "*) ziel=\"$PWD/$ziel\" ;;")} {print}'
# 14. Mehrere -C werden verrechnet, als zaehle nur das erste.
mutante "mehrere -C: nur das erste zaehlt" '{sub(/a_ort="\$ziel"; mit_c=1/, "[ \"$mit_c\" -eq 1 ] || a_ort=\"$ziel\"; mit_c=1")} {print}'
# 15. Positivliste laesst einen Vorsatz durch (cd, env -C, VAR=… vor git).
mutante "Positivliste laesst Vorsatz durch" "$(ersetze '^  n=\$\{#w\[@\]\}$' vorsatz)"
# 16. Ein anderes Programm als Filter hinter einer Pipe oder vor git zugelassen.
mutante "Abschnitt ohne git zugelassen" '{sub(/\[ "\$pipe" -eq 1 \] && \[ "\$heredoc" -eq 0 \] && \[ "\$\{f\[0\]\}" = w \] \|\| return 1/, "a_unter=\"|filter\"; return 0")} {print}'
# 17. Fixrunde 3: Ein "lesender" Vorgaenger vor add gilt wieder als harmlos
#     (git log --output=.env; git add .env — Codex F1 @94ef6ed).
mutante "Vorgaenger vor add zugelassen" "$(ersetze 'in add [|] commit [|] ..[)] ;; [*][)] return 1' vorgaenger)"
# 17a. & in einer Zeile mit add/commit zugelassen (keine Ausfuehrungsreihenfolge).
mutante "& in add-Zeile zugelassen" "$(ersetze '^STAGE_OPS=' undop)"
# 17b. Filter hinter einer Pipe vor add zugelassen (sort -o .env — Codex F2 @94ef6ed).
mutante "Filter vor add zugelassen" "$(ersetze 'in add [|] commit [|] ..[)] ;; [*][)] return 1' filterabschnitt | sed 's/ {print}$//') $(ersetze '^STAGE_OPS=' filterop)"
# 17c. Fixrunde 5: Zeichen-Positivliste um = erweitert (zsh EQUALS, a=b.md, ""=.env).
mutante "Zeichenliste um = erweitert" "$(ersetze '^PFAD_ZEICHEN=' zeichen_gleich)"
# 17d. Zeichen-Positivliste um ~ erweitert (Tilde, extendedglob-Negation).
mutante "Zeichenliste um ~ erweitert" "$(ersetze '^PFAD_ZEICHEN=' zeichen_tilde)"
# 17f. Quote-Verkettung zugelassen: doppelte Quotes werden vor der Pruefung entfernt
#      (a"b", "a.md" — Codex N1-Variante @e99605c).
mutante "Quote-Verkettung zugelassen" "$(ersetze 'local r="[$][{]rw' verkettung)"
# 17e. Ein Abschnitt nur aus einer Umleitung gilt als leer (Codex P28 @ed711bf).
mutante "Umleitungsabschnitt als leer" '{sub(/r\) umleitung=1; continue ;;/, "r) continue ;;")} {print}'
# 17g. Fixrunde 6 H1: Nach dem Here-Document-Begrenzer darf alles folgen ('EOF'#x).
mutante "Here-Document: Zeichen nach Begrenzer" "$(ersetze '[$]d.\"[[]' hd_nachsatz)"
# 17h. H2: Unquotierte Globs vor -- zugelassen (Datei -f wird zur Option).
mutante "Glob vor -- zugelassen" "$(ersetze '^  case \"[$][{]uq[[][$]1' glob_offen)"
# 17i. H3: commit --interactive/--patch wie -a gemessen.
mutante "interaktiver Commit zugelassen" '{sub(/--all\) alle=1 ;;/, "--all | --patch | --interactive) alle=1 ;;")} {print}'
# 17j. H4: -F/--file mit beliebiger Datei (Dateiinhalt in der Nachricht).
mutante "-F mit Datei zugelassen" '{sub(/\[ "\$\{w\[\$j\]\}" = - \] && \[ "\$\{f\[\$j\]\}" = w \] \|\| return 1/, ":")} {print}'
# 17k. N-H2 (Fixrunde 7): Gescheiterter Trockenlauf gilt als "nichts betroffen".
mutante "Trockenlauf-Fehler offen" '{sub(/\[ "\$rc" -eq 0 \] \|\| messfehler "Trockenlauf"/, ":")} {print}'
# 17l. N-H1: $, Backtick, Backslash, ! ausserhalb einfacher Quotes zugelassen.
mutante "Expansion zugelassen" '{gsub(/expansion_frei_alle \|\| return 1/, ":")} {print}'
# 17m. N-M4: Unlesbare Musterdatei faellt still auf die Vorgaben zurueck.
mutante "Musterdatei unlesbar ignoriert" '/Schutzmuster nicht lesbar/{sub(/exit 2/, "true")} {print}'
# 17n. LF im Pfad: Trockenlauf-Zeilen ohne strenge Form und ohne Existenzpruefung.
mutante "Trockenlauf nicht streng gelesen" '/Trockenlauf nicht eindeutig lesbar/{sub(/messfehler "[^"]*"/, ":")} {print}'
# 18. Datenargument wird ausgewertet: Commit-Nachricht mit $ sperrt (Fehlalarm).
mutante "Datenargument ausgewertet" '{sub(/then wert=0; glob_frei "\$j" \|\| return 1; continue; fi/, "then wert=0; glob_frei \"$j\" || return 1; literal_ok \"$j\" || return 1; continue; fi")} {print}'
# 19. $( und ${ in doppelten Anfuehrungszeichen gelten als harmloses $.
mutante "Substitution in Nachricht zugelassen" '/\$\(.\* \| .\$\{.\*\) return 1 ;;/{sub(/return 1 ;;/, "merk_dazu d; rest=\"${rest:1}\" ;;")} {print}'
# 20. Here-Document der Nachricht endet am LETZTEN statt am ersten Begrenzer.
mutante "Here-Document: letzter Begrenzer" "$(ersetze 'nach="\$\{t#\*' heredoc)"
# 21. $'…' gilt als einfache Anfuehrungszeichen (ANSI-C-Quoting uebersehen).
mutante "\$'…' wie einfache Quotes" "$(ersetze '^ohne_einfache=' ansi1 | sed 's/ {print}$//') $(ersetze '^ROH_SPERRE=' ansi2)"
# 22. Relevanz ohne Entquotung: g"i"t wird nicht als git erkannt.
mutante "Entquotung entfernt" '/^lose=/{print "lose=$(printf \"%s\" \"$zeile\" | tr \"\\n\\t\" \"  \" | tr \"A-Z\" \"a-z\")"; next} {print}'
# 23. Relevanz achtet auf Gross-/Kleinschreibung: GIT add uebersehen (macOS startet /usr/bin/GIT).
mutante "GIT in Grossbuchstaben uebersehen" '/^lose=/{sub(/ \| tr .A-Z. .a-z.\)$/, ")")} {print}'
# 24. Zeilenfortsetzung nicht entfernt: g\<Zeilenende>it wird uebersehen.
mutante "Zeilenfortsetzung nicht entfernt" '/^zeile=/{print "zeile=\"$befehl\""; next} {print}'
# 25. $ in einfachen Quotes zaehlt wieder als Expansion (Fehlalarm B4, #26).
mutante "Dollar in einfachen Quotes als Expansion" '/^ohne_einfache=/{print "ohne_einfache=\"$zeile\""; next} {print}'
# 26. Expansionserkennung entfernt: $ ohne git add wird nicht mehr breit gemessen.
mutante "Expansion uebersehen" '/case "\$ohne_einfache" in .*expansion=1/{next} {print}'
# 27. Breite Messung wieder im Prozessverzeichnis.
mutante "breite Messung ignoriert cwd" '/^cd "\$befehl_ort" \|\|/{print ":"; next} {print}'
# 28. -f bei der breiten Messung vergessen: git add -f . nimmt eine ignorierte .env auf.
mutante "-f breit nicht gemessen" '{sub(/add -A --dry-run \$\{mess_optionen\[@\]\+"\$\{mess_optionen\[@\]\}"\}/, "add -A --dry-run")} {print}'

# Blockcodes allein reichen nicht: Ohne Begruendung ist die Sperre stumm.
mutante "cwd-Blockgruende fehlen" '{gsub(/echo "BLOCKIERT — (cwd ist kein vorhandenes Verzeichnis\.|Wechsel nach cwd gescheitert; Befehl nicht messbar\.|Repo aus cwd nicht bestimmbar; Befehl nicht messbar\.)" >&2; /, "")} {print}'
# Logisches cd verrechnet Symlinks mit .. gegen den falschen Arbeitsbaum.
mutante "git -C logisch statt physisch" '{sub(/cd -P "\$ziel"/, "cd \"$ziel\"")} {print}'
# Ein fehlgeschlagener Wechsel muss genau diesen Sicherheitszweig pruefen.
mutante "cwd-Wechsel scheitert offen" '/^cd "\$befehl_ort" \|\|/{sub(/exit 2/, "exit 0")} {print}'

echo
echo "$erkannt erkannt, $blind blind"
[ "$blind" -eq 0 ]
