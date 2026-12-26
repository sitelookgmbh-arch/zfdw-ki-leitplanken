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
# Lange Faelle der Suite (Grenze, Laufzeit) nur fuer die Mutanten, die sie belegen.
lange=0
# Kontext-Suite (test-git-kontext.sh) fuer alle Mutanten ausser denen, deren Fall in
# test-guard.sh selbst steht und die ein Muster nennen (Laufzeit des CI-Jobs).
kontext=1

# Voraussetzung (N-1): Der Verhaltensvergleich und seine Werkzeug-Mutante lesen den
# Ausgangsstand e983bd6 per git show. Im flachen Klon fehlt er — dann sofort und
# verstaendlich abbrechen statt nach Minuten mit einem Python-Traceback.
if ! git -C "$hier" cat-file -e 'e983bd6^{commit}' 2>/dev/null; then
  echo "Abbruch: Der Rot-Beweis braucht die Git-Historie bis e983bd6 (Verhaltensvergleich)."
  echo "Flacher Klon? Historie nachladen: git fetch --unshallow (CI: actions/checkout mit fetch-depth: 0)."
  exit 1
fi

# Vorbedingung: Gegen das Original muss die Suite gruen sein. Sonst beweist
# ein Rot gegen die Mutanten nichts — es waere ohnehin rot.
# Die Mutanten laufen in Gruppen zu PARALLEL (der CI-Job lief sonst in sein Zeitlimit). Deshalb
# muss das Original auch unter dieser Last gruen sein: Ein Rot durch Last waere kein Beweis.
PARALLEL="${ROT_BEWEIS_PARALLEL:-3}"
case "$PARALLEL" in '' | *[!0-9]* | 0*) echo "Abbruch: ROT_BEWEIS_PARALLEL muss eine Zahl ab 1 sein."; exit 1 ;; esac
pids=""; i=0
while [ "$i" -lt "$PARALLEL" ]; do "$suite" >/dev/null 2>&1 & pids="$pids $!"; i=$((i+1)); done
for pid in $pids; do
  if ! wait "$pid"; then
    echo "Abbruch: Die Suite ist schon gegen den unveraenderten Guard rot."
    exit 1
  fi
done

mutante_lauf() { # name  awk-programm  [muster] — ein Urteil auf stdout, zaehlt nicht selbst
  # Mit muster genuegt Rot allein nicht: Eine FEHL-Zeile der Suite muss muster enthalten,
  # damit belegt ist, dass genau der zugehoerige Fall anschlaegt (Fixrunde 8).
  local name="$1" programm="$2" muster="${3:-}" datei ausgabe
  datei="$werkstatt/m${gestartet}_$(printf '%s' "$name" | tr -c 'a-z0-9' '_').sh"
  awk "$programm" "$original" > "$datei"
  if ! bash -n "$datei"; then
    printf '  ????  %s: Mutante syntaktisch ungueltig\n' "$name"
    return
  fi
  chmod +x "$datei"
  if cmp -s "$datei" "$original"; then
    printf '  ????  %-44s Mutation hat nichts geaendert — Mutante pruefen\n' "$name"
    return
  fi
  if ausgabe=$(GUARD="$datei" GUARD_LANGE_FAELLE="$lange" GUARD_KONTEXT="$kontext" "$suite" 2>&1); then
    printf '  BLIND %-44s Suite bleibt gruen\n' "$name"
  elif [ -n "$muster" ] && ! printf '%s\n' "$ausgabe" | grep -E '^ *FEHL ' | grep -qF -- "$muster"; then
    printf '  BLIND %-44s rot, aber nicht im Fall: %s\n' "$name" "$muster"
    printf '%s\n' "$ausgabe" | grep -E '^ *FEHL ' | head -n 5 | sed 's/^ */          stattdessen: /'
  else
    printf '  rot   %-44s erkannt\n' "$name"
  fi
}

# Startet eine Mutante; die Ergebnisse sammelt einsammeln in der Reihenfolge des Starts ein.
# Die langen Faelle (lange=1) haengen an der Laufzeit und laufen deshalb einzeln.
gestartet=0; eingesammelt=0
mutante() {
  if [ "$lange" -eq 1 ]; then einsammeln; fi
  gestartet=$((gestartet+1))
  mutante_lauf "$@" > "$werkstatt/urteil-$gestartet" 2>&1 &
  if [ "$lange" -eq 1 ] || [ $((gestartet-eingesammelt)) -ge "$PARALLEL" ]; then einsammeln; fi
}
einsammeln() {
  local urteil
  wait
  while [ "$eingesammelt" -lt "$gestartet" ]; do
    eingesammelt=$((eingesammelt+1)); urteil="$werkstatt/urteil-$eingesammelt"
    cat "$urteil"
    # Genau ein Urteil je Mutante; ein abgebrochener Lauf ohne Urteil zaehlt als blind.
    if [ "$(grep -cE '^  (rot  |BLIND|\?\?\?\?) ' "$urteil")" -eq 1 ] && grep -q '^  rot   ' "$urteil"; then
      erkannt=$((erkannt+1))
    else
      blind=$((blind+1)); grep -qE '^  (BLIND|\?\?\?\?) ' "$urteil" || echo "  ????  Mutante $eingesammelt: kein eindeutiges Urteil"
    fi
  done
}

# werkzeug_mutante name datei awk-programm muster — Mutante eines Pruefwerkzeugs (Fixrunde 8,
# R-M1 bis R-M4): Die Kontrollen der Tests selbst muessen rot werden koennen. Gegen den
# unveraenderten Guard muss das mutierte Werkzeug scheitern UND muster ausgeben.
werkzeug_mutante() {
  local name="$1" quelle="$hier/$2" programm="$3" muster="$4" datei ausgabe rc
  datei="$werkstatt/w_$(printf '%s' "$name" | tr -c 'a-z0-9' '_')_${2##*/}"
  awk "$programm" "$quelle" > "$datei"
  case "$datei" in
    *.py) python3 -m py_compile "$datei" 2>/dev/null ;;
    *) bash -n "$datei" ;;
  esac || { printf '  ????  %s: Mutante syntaktisch ungueltig\n' "$name"; blind=$((blind+1)); return; }
  if cmp -s "$datei" "$quelle"; then
    printf '  ????  %-44s Mutation hat nichts geaendert — Mutante pruefen\n' "$name"
    blind=$((blind+1)); return
  fi
  case "$datei" in
    *.py) ausgabe=$(VERGLEICH_ROOT="$hier/../.." GUARD="$original" python3 "$datei" </dev/null 2>&1); rc=$? ;;
    *) ausgabe=$(GUARD="$original" bash "$datei" </dev/null 2>&1); rc=$? ;;
  esac
  if [ "$rc" -eq 0 ]; then
    printf '  BLIND %-44s Werkzeug bleibt gruen\n' "$name"; blind=$((blind+1))
  elif ! printf '%s\n' "$ausgabe" | grep -qF -- "$muster"; then
    printf '  BLIND %-44s rot, aber ohne: %s\n' "$name" "$muster"; blind=$((blind+1))
  else
    printf '  rot   %-44s erkannt\n' "$name"; erkannt=$((erkannt+1))
  fi
}

# Ersatzzeilen mit Anfuehrungszeichen stehen in Dateien; das awk-Programm liest sie.
export ERSATZ_DIR="$werkstatt"
ersatz() { cat > "$werkstatt/$1"; }   # ersatz <name> <<'EOF' … EOF
ersetze() { printf '/%s/{while ((getline l < (ENVIRON["ERSATZ_DIR"] "/%s")) > 0) print l; next} {print}' "$1" "$2"; }

# Aussensicht 25.12.2026, A3: Alle Leerzeichen im Schutzmuster entfallen wieder.
ersatz musterzeile_leer <<'EOF'
      zeile="${zeile//[[:space:]]/}"
EOF
# Fixrunde 1 zu #49, H2: Ein Begrenzer, der mit - beginnt, gilt wieder nicht als offen.
ersatz heredoc_minus <<'EOF'
passt "<<-?[[:blank:]]*[^[:blank:]'\"\\<-]" "$zeile" && ohne_einfache="$zeile"
EOF
# Fixrunde 2 zu #49, M-A1: Als offen gelten nur Begrenzer, die mit einem Wortzeichen beginnen,
# und die Formen mit Minus; <<.EOF und <<: fallen durch.
ersatz heredoc_wort <<'EOF'
passt "<<([[:alnum:]_]|[[:blank:]]+[-[:alnum:]_]|-[[:blank:]]*[-[:alnum:]_])" "$zeile" && ohne_einfache="$zeile"
EOF
# Nachtrag zu #45: Musterzeilen wieder per tr, ohne Statuspruefung.
ersatz musterzeile_tr <<'EOF'
      zeile="$(printf '%s' "$zeile" | tr -d '[:space:]')"
EOF
# Fixrunde 1 zu #45: die alte Ersetzung der Zeilenfortsetzungen, hinter der awk-Fassung.
ersatz fortsetzung_alt <<'EOF'
zeile="${zeile%x}"; zeile="${zeile%x}"
zeile="${befehl//\\$'\n'/}"
EOF
# Nr. 30: Zeilenumbruch in der Zeichenmenge fuer einfach quotierte Pfade.
ersatz druckbar_umbruch <<'EOF'
DRUCKBAR=']'' !"#$%&()*+,./0123456789:;<=>?@ABCDEFGHIJKLMNOPQRSTUVWXYZ[\\^_`abcdefghijklmnopqrstuvwxyz{|}~-'
DRUCKBAR="]"$'\n'"${DRUCKBAR#]}"
EOF
ersatz ansi1 <<'EOF'
ohne_einfache=$(printf '%s' "$zeile" | sed "s/[$]*'[^']*'//g")
EOF
ersatz ansi2 <<'EOF'
ROH_SPERRE='GIT_|--split-string|(^|[^A-Za-z0-9_])eval([^A-Za-z0-9_]|$)|(^|[^A-Za-z0-9_])env[[:space:]]+(-[^[:space:]]*[[:space:]]+)*-[A-Za-z]*S|[(){}`]|\$\('
EOF
ersatz heredoc_letzter <<'EOF'
            if [ "$lauf" = "$hd" ]; then case "${rest#"$lauf"}" in *$'\n'"$hd" | *$'\n'"$hd"$'\n'*) ;; *) rest="${rest#"$lauf"}"; break ;; esac; fi
EOF
# Fixrunde 8, R-H1: die fruehere Ausnahme -m "$(cat <<'EOF' … )" (vereinfacht: Begrenzer EOF).
ersatz cat_nachricht <<'EOF'
            "\$(cat <<'EOF'"*) t="${rest#*$'\n'EOF$'\n'}"; rest="${t#)}"; bw="$bw<hd>" ;;
            '$('* | '${'*) return 1 ;;
EOF
ersatz cat_nachricht_h <<'EOF'
            "\$(cat <<'EOF'"*) t="${rest#*$'\n'EOF$'\n'}"; rest="${t#)}"; bw="$bw<hd>"; merk_dazu h ;;
            '$('* | '${'*) return 1 ;;
EOF
ersatz h_ausnahme <<'EOF'
    case "${f[$i]}" in *h*) continue ;; esac
    case "${aqv[$i]}" in *'$'* | *'`'* | *'\'* | *'!'*) return 1 ;; esac
EOF
# Fixrunde 8, R-M2: Der Vergleichs-Wrapper laesst einen Gleichheitsfall (make -C) ohne Logzeile.
ersatz vergleich_luecke <<'EOF'
neu=$?
case "$input" in *'make -C'*) exit "$neu" ;; esac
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
# 5. Die breite Messung faellt aus: Jeder breite Trockenlauf gilt als gescheitert.
mutante "breite Messung faellt aus" '{gsub(/roh=\$\(git -C "\$wurzel" add -(u|A) --dry-run[^)]*\); rc=\$\?/, "roh=; rc=1")} {print}'
# 6. Pre-commit-Modus sieht den Index nicht (liest eine leere Kandidatenliste).
mutante "--staged sieht den Index nicht" '{sub(/git diff --cached --name-only -z --diff-filter=ACMRTUXB/, "true")} {print}'
# 6a. Fixrunde 8, R-H2: --staged ohne T (Typwechsel Symlink -> Datei faellt heraus).
mutante "--staged ohne Typwechsel T" '{sub(/--diff-filter=ACMRTUXB/, "--diff-filter=ACMRUXB")} {print}' 'R-H2 --staged mit Typwechsel'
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
# 20. Here-Document (-F -) endet am LETZTEN statt am ersten Begrenzer. (Bis Fixrunde 7 fuer
#     die cat-Form, die mit Fixrunde 8 entfaellt.)
mutante "Here-Document: letzter Begrenzer" "$(ersetze 'if \[ "[$]lauf" = "[$]hd" \]' heredoc_letzter)" 'Here-Document -F -: Code nach erstem Begrenzer'
# 20a. Fixrunde 8, R-H1: -m "$(cat <<'EOF' … )" wieder zugelassen (Sperre zurueckgenommen).
mutante "cat-Here-Document als Nachricht zugelassen" "$(ersetze "'[$][(]'[*] [|] '[$][{]'[*][)] return 1" cat_nachricht)" 'R-H1 -m mit cat-Here-Document allein'
# 20b. Dazu die fruehere Befreiung des ganzen Wortes von der Expansionspruefung (Merkmal h):
#      "$(cat …)""$@" wird zu -m xx -a (Codex R-H1 @d39726f).
mutante "cat-Here-Document befreit das ganze Wort" "$(ersetze "'[$][(]'[*] [|] '[$][{]'[*][)] return 1" cat_nachricht_h | sed 's/ {print}$//') $(ersetze '^    case "[$][{]aqv' h_ausnahme)" 'R-H1 Here-Document plus "$@"'
# 21. $'…' gilt als einfache Anfuehrungszeichen (ANSI-C-Quoting uebersehen).
mutante "\$'…' wie einfache Quotes" "$(ersetze '^ohne_einfache=' ansi1 | sed 's/ {print}$//') $(ersetze '^ROH_SPERRE=' ansi2)"
# 22. Relevanz ohne Entquotung: g"i"t wird nicht als git erkannt.
mutante "Entquotung entfernt" '/^lose=/{print "lose=$(printf \"%s\" \"$zeile\" | tr \"\\n\\t\" \"  \" | tr \"A-Z\" \"a-z\")"; next} {print}'
# 23. Relevanz achtet auf Gross-/Kleinschreibung: GIT add uebersehen (macOS startet /usr/bin/GIT).
mutante "GIT in Grossbuchstaben uebersehen" '/^lose_fassung/{sub(/ \| tr .A-Z. .a-z.; [}]$/, "; }")} {print}'
# 24. Zeilenfortsetzung nicht entfernt: g\<Zeilenende>it wird uebersehen.
mutante "Zeilenfortsetzung nicht entfernt" '/^zeile="[$][{]zeile%x[}]"/{print "zeile=\"$befehl\""; next} {print}'
# 25. $ in einfachen Quotes zaehlt wieder als Expansion (Fehlalarm B4, #26).
mutante "Dollar in einfachen Quotes als Expansion" '/^ohne_einfache=/{print "ohne_einfache=\"$zeile\""; next} {print}'
# 26. Expansionserkennung entfernt: $ ohne git add wird nicht mehr breit gemessen.
mutante "Expansion uebersehen" '/case "\$ohne_einfache" in .*expansion=1/{next} {print}'
# 27. Breite Messung wieder im Prozessverzeichnis.
mutante "breite Messung ignoriert cwd" '/^cd "\$befehl_ort" \|\|/{print ":"; next} {print}'
# 28. -f bei der breiten Messung vergessen: git add -f . nimmt eine ignorierte .env auf.
mutante "-f breit nicht gemessen" '{sub(/add -A --dry-run \$\{mess_optionen\[@\]\+"\$\{mess_optionen\[@\]\}"\}/, "add -A --dry-run")} {print}'
# 29. Einfache Anfuehrungszeichen werden immer gestrichen, auch neben " und \
#     (ein woertliches ' verdeckt dann eine Expansion).
mutante "' immer gestrichen" '/Quote-Zweifel$/ {next} {print}' 'in doppelten Quotes verdeckt nichts'
# 30. Ein Zeilenumbruch am Ende eines Pfads in einfachen Quotes geht durch.
mutante "Zeilenumbruch im Pfad zugelassen" "$(ersetze '^DRUCKBAR=' druckbar_umbruch)" 'Zeilenumbruch am Ende'

# Blockcodes allein reichen nicht: Ohne Begruendung ist die Sperre stumm.
mutante "cwd-Blockgruende fehlen" '{gsub(/echo "BLOCKIERT — (cwd ist kein vorhandenes Verzeichnis\.|Wechsel nach cwd gescheitert; Befehl nicht messbar\.|Repo aus cwd nicht bestimmbar; Befehl nicht messbar\.)" >&2; /, "")} {print}'
# Logisches cd verrechnet Symlinks mit .. gegen den falschen Arbeitsbaum.
mutante "git -C logisch statt physisch" '{sub(/cd -P "\$ziel"/, "cd \"$ziel\"")} {print}'
# Ein fehlgeschlagener Wechsel muss genau diesen Sicherheitszweig pruefen.
mutante "cwd-Wechsel scheitert offen" '/^cd "\$befehl_ort" \|\|/{sub(/exit 2/, "exit 0")} {print}'

# Eingabe, Laenge und Laufzeit (Zeitlimit 21.12.2026). Die Eingabefaelle laufen immer,
# die langen Faelle nur hier (lange=1).
# Ab hier nennt jede Mutante ein Muster, dessen Fall in test-guard.sh selbst steht: Die
# Kontext-Suite laeuft fuer sie nicht mit (Laufzeit des CI-Jobs, Grenze 20 min).
kontext=0
lange=1
# Laengengrenze fehlt: Ein Befehl ueber 50.000 Bytes wird zerlegt statt gesperrt.
mutante "Laengengrenze fehlt" '/^if \[ "\$laenge" -gt "\$LAENGE_MAX" \]; then$/{sub(/then$/, "then :; fi; if false; then")} {print}' \
  'ueber der Grenze, harmlos'
# Leere Eingabe laeuft wieder durch.
mutante "leere Eingabe laeuft durch" '/^if \[ -z "\$inhalt_ohne_leerraum" \]; then$/{print "if false; then"; next} {print}' 'leere Eingabe'
# Unlesbares JSON gilt wieder als Befehlstext (Stand vor dem Zeitlimit).
mutante "unlesbares JSON als Befehlstext" \
  '/^if ! befehl=\$\(/{sub(/; then$/, "; false; then")} /^\[ -n "\$befehl" \] \|\| exit 0$/{print "[ -z \"$befehl\" ] \\&\\& befehl=\"$eingabe\""; next} {print}' \
  'abgeschnittenes JSON, harmlos'
# Zerlegung ohne Fenster: jeder Schritt kopiert die ganze Zeile (quadratisch). Gebunden an
# die Messung des Fensters, nicht an einen Zeitlimit-Fall: Welche davon ohne Fenster ins
# Zeitlimit laufen, haengt vom Rechner ab (#45: Mac 4, Linux-Runner 2, der fruehere Zielfall
# nicht darunter).
mutante "Zerlegung ohne Fenster" '/^FENSTER=[0-9]+$/{print "FENSTER=1000000"; next} {print}' \
  'Fenster begrenzt den Arbeitsausschnitt'
# Nachladen ohne mark: Die Rohform der Woerter verliert die nachgeladenen Teile.
mutante "Nachladen vergisst mark" '{sub(/ mark="\$mark\$stueck";/, "")} {print}' '(Fenster 3)'
# Vorausschau laedt nicht nach: Schliessende Anfuehrungszeichen hinter dem Fenster fehlen.
mutante "Vorausschau laedt nicht nach" '/^    nachladen \|\| return 0$/{print "    return 0"; next} {print}' \
  'langes Wort unter der Grenze, harmlos'
# Fixrunde 1 zu #45: Zeilenfortsetzungen wieder per Musterersatz (quadratisch). Zielfall sind
# 300.000 Bytes mit 150.000 Fortsetzungen: Unter bash 5.2 (CI, Linux) blieben 50.000 Bytes
# unter dem Zeitlimit, unter bash 3.2 (macOS) auch 300.000 Bytes nicht.
mutante "Zeilenfortsetzung per Musterersatz" "$(ersetze '^zeile="[$][{]zeile%x[}]"; zeile=' fortsetzung_alt)" \
  'Fortsetzungen weit ueber der Grenze'
# Ohne Schrittgrenze wird jedes $ einzeln zerlegt; die Zeile wird spaet und anders gesperrt.
mutante "Schrittgrenze fehlt" '/^SCHRITTE_MAX=[0-9]+$/{print "SCHRITTE_MAX=100000000"; next} {print}' \
  'viele $ in doppelten Anfuehrungszeichen'
lange=0
# Ohne Abschnittsgrenze werden 21 add-Abschnitte einzeln gemessen und durchgelassen.
mutante "Abschnittsgrenze fehlt" '/^ABSCHNITTE_MAX=[0-9]+$/{print "ABSCHNITTE_MAX=100000"; next} {print}' \
  '21 add-Abschnitte in einer Zeile'
# Puffer am Wortende nicht geleert: Kurze Woerter kommen leer an.
mutante "Wortpuffer nicht geleert" '{sub(/^    puffer_leeren$/, "    :")} {print}' 'git add einer harmlosen Datei'
# Die Zeichenpruefung in einfachen Quotes fehlt (frueher tr in einer Subshell je Wort).
mutante "Druckbar-Pruefung fehlt" '{sub(/case "\$innen" in \*\[!\$DRUCKBAR\]\*\) return 1 ;; esac ;;/, ";;")} {print}' \
  'Nicht-ASCII in einfachen Quotes'
# Fixrunde 2 zu #45: Ein scheiterndes Werkzeug vor der Relevanzentscheidung laesst wieder durch.
mutante "awk-Fehler ignoriert" '{sub(/ && printf x\) \|\| werkzeug_fehler awk$/, "; printf x)")} {print}' \
  'awk scheitert, git add .env'
mutante "tr-Fehler ignoriert" '/^lose=/{sub(/ \|\| werkzeug_fehler tr$/, "")} {print}' 'tr scheitert, git add .env'
mutante "sed-Fehler ignoriert" '/^ohne_einfache=\$\(/{sub(/ \|\| werkzeug_fehler sed$/, "")} {print}' \
  'sed scheitert, Expansion bei .env'
mutante "grep-Fehler gilt als kein Treffer" '{sub(/\*\) werkzeug_fehler grep ;;/, "*) return 1 ;;")} {print}' \
  'grep scheitert, git add .env'
mutante "wc-Fehler ignoriert" '/^laenge=\$\(/{sub(/ \|\| werkzeug_fehler wc$/, "")} /^\[ -n "\$laenge" \] \|\| werkzeug_fehler wc$/{next} {print}' \
  'wc scheitert, git add .env'
# Ohne LC_ALL=C haengt die Zeichenpruefung an der Spracheinstellung. Belegen kann das nur ein
# Rechner mit ja_JP.SJIS; fehlt sie, steht die Mutante sichtbar als uebersprungen da.
if locale -a 2>/dev/null | tr 'A-Z' 'a-z' | grep -qx 'ja_jp.sjis'; then
  mutante "Zeichenpruefung ohne LC_ALL=C" '/^  local LC_ALL=C$/{next} {print}' 'unter ja_JP.SJIS'
else
  printf '  skip  %-44s ja_JP.SJIS fehlt auf diesem Rechner\n' "Zeichenpruefung ohne LC_ALL=C"
fi
# Nachtrag zu #45: Scheitert tr beim Lesen der Musterdatei, gelten still die Vorgaben.
mutante "Musterzeilen per tr ohne Pruefung" "$(ersetze '^      zeile="[$][{]zeile#.*space' musterzeile_tr)" \
  'tr scheitert, eigenes Muster, --staged'
# Aussensicht 25.12.2026, A1: stage, update-index und apply --cached wieder uebersehen.
mutante "git stage uebersehen" '/^passt .*stage[$][{]WE[}]" "[$]lose_stage"/{next} {print}' 'git stage: Datei benannt'
mutante "git stage nicht gemessen" '/a_unter=add   # git-stage/{next} {print}' 'git stage harmlos, .env daneben'
mutante "update-index uebersehen" '{sub(/commit[|]update-index[)]/, "commit)")} {print}' 'update-index ohne --add (verfolgt)'
mutante "apply: Positivliste ohne Wirkung" '/^  passt "[$][{]APPLY_WORT[}][$][{]WE[}]" "[$]rest_apply"/{next} {print}' \
  'apply --c?ched (Datei --cached)'
# A2: mehrzeilige Quotes, Here-Document ohne Quotes, Kommentar mit Backslash am Zeilenende.
mutante "mehrzeilige Quotes je Zeile gestrichen" '/^  if \[ "[$]verdeckt" != 0 \]; then$/{print "  if false; then"; next} {print}' \
  'Expansion zwischen mehrzeiligen Quotes'
mutante "Here-Document ohne Quotes uebersehen" '/^passt "<<[(]/{next} {print}' 'Here-Document ohne Quotes expandiert'
# Fixrunde 1 zu #49: H1 (Buendel nur mit bekannten Buchstaben), H2 (Begrenzer mit -), M1
# (Abkuerzungen nur ab --cach/--index/--3way; im Quote-Zweifel zaehlt nur $, kein Backtick).
mutante "apply: Buendel nur mit bekannten Buchstaben" '{sub(/-\[\^\[:space:\]-\]\*3/, "-[nrvz]*3")} {print}' 'Huelle: hub apply -q3'
mutante "Here-Document mit Minus-Begrenzer uebersehen" "$(ersetze '^passt "<<[(]' heredoc_minus)" 'Here-Document << -EOF'
mutante "apply: kuerzeste Abkuerzungen uebersehen" '{sub(/--\(ca[|]ind[|]3\)/, "--(cach|index|3way)")} {print}' 'Huelle: hub apply --ca'
mutante "Backtick im Quote-Zweifel uebersehen" '/gsub\(\/\[[$]`\]\/, "", ganz\)/{gsub(/\[[$]`\]/, "[$]")} {print}' 'nur Backticks zwischen Quotes'
mutante "Quotes in verbundenen Zeilen gestrichen" '/^ohne_einfache=/{sub(/"[$]befehl"/, "\"$zeile\"")} {print}' \
  'Kommentar endet auf Backslash'
# Fixrunde 2 zu #49. H-N1: Eine erkannte Expansion schaltet die Mehrzeilen-Sperre wieder ab.
mutante "Mehrzeilen-Sperre nur ohne Expansion" \
  '/^if \[ "[$]git_stage" -eq 0 \]; then$/{print "if [ \"$git_stage\" -eq 0 ] && [ \"$expansion\" -eq 0 ]; then"; next} {print}' \
  'mehrzeilige Quotes in << -EOF, add -f'
# H-A1: die Positivliste an einzelnen Stellen zu weit.
mutante "apply: --cached in der Positivliste" '{sub(/--\(check[|]stat/, "--(check|cached|stat")} {print}' 'apply --cached'
mutante "apply: Globzeichen in der Positivliste" '{sub(/-\[Rvqz\]/, "-[Rvqz?]")} {print}' 'apply -? (Datei -3)'
mutante "apply: -N in der Positivliste" '{sub(/-\[Rvqz\]/, "-[RvqzN]")} {print}' 'apply -N (leerer Eintrag)'
mutante "apply: xargs als harmloser Vorsatz" '{sub(/[|]command[|]env[|]/, "|command|xargs|env|")} {print}' \
  'xargs haengt --cached an apply'
mutante "apply: &> als Trenner gelesen" '/^    gsub\(\/&>\//{next} {print}' 'apply &>log --cached'
mutante "apply: Alias entwertet" '/^  case "[$]lose" in \*alias\*/{next} {print}' 'Alias fuer apply, Option aus Glob'
# M-A1 und M-N1, die drei Mutanten der Codex-Pruefung.
mutante "apply: --3way uebersehen" '{sub(/--\(ca[|]ind[|]3\)/, "--(ca|ind)")} {print}' 'Huelle: hub apply --3way'
mutante "Begrenzer nur mit Wortzeichen oder Minus" "$(ersetze '^passt "<<[(]' heredoc_wort)" 'Here-Document <<.EOF'
mutante "Guard stagt selbst und sperrt dann" \
  '{print} /^befehl_ort=/{print "case \"$befehl\" in \"git apply --cached \"*) (cd \"$befehl_ort\" && eval \"$befehl\") ;; esac"}' \
  'Index schon nach dem Guard veraendert'
# Nachlauf zu #49, M1: add in einem freigegebenen apply-Aufruf; zu weit entfernt; trotz Expansion.
mutante "apply: --no-add sperrt ueber den Wortteil" '/^    lose_stage=[$][(]apply_rest 3/{print "    lose_stage=\"$lose\""; next} {print}' \
  'apply --no-add  '
mutante "apply: git verschwindet mit dem Aufruf" '{sub(/if [(]stufe == 3[)] print "git"; /, "")} {print}' \
  'apply --no-add, danach hub add'
mutante "apply: Rest der Zeile mit entfernt" '{sub(/if [(]stufe == 3[)] print "git"; continue/, "if (stufe == 3) { print \"git\"; break } continue")} {print}' \
  'frei && git add  '
mutante "apply: add neben Variable entfernt" '/^  if \[ "[$]expansion" -eq 0 \]; then$/{print "  if true; then"; next} {print}' \
  'apply --exclude=add.md neben Variable'
# A3: Leerzeichen im Schutzmuster.
mutante "Leerzeichen im Muster entfernt" "$(ersetze '^      zeile="[$][{]zeile#.*space' musterzeile_leer)" \
  'Muster mit Leerzeichen, Bulk-Add'
# Fixrunde 3 zu #45: Scheitert cat nach einem gueltigen Anfang, galt die Eingabe als ohne Befehl.
mutante "cat-Fehler ignoriert" '/^eingabe=\$\(cat\) \|\| werkzeug_fehler cat$/{print "eingabe=$(cat)"; next} {print}' \
  'cat scheitert nach der ersten Zeile'
kontext=1
einsammeln

echo
echo "Mutanten der Pruefwerkzeuge (Fixrunde 8):"
# Vorbedingung wie oben: Gegen den unveraenderten Guard ist der Vergleich gruen.
if ! python3 "$hier/test-verhaltensvergleich.py" </dev/null >/dev/null 2>&1; then
  echo "Abbruch: Der Verhaltensvergleich ist schon gegen den unveraenderten Guard rot."
  exit 1
fi
# R-M1: Die Index-Kontrolle der Proben wertet den Exitcode von ls-files nicht aus.
werkzeug_mutante "R-M1 ls-files-Exitcode ignoriert" test-git-kontext.sh \
  '{sub(/ \|\| \{ echo "Index-Abfrage scheiterte"; return; \}/, "")} {print}' 'FEHL R-M1 ls-files Exit 128'
# R-M1: Jeder Fehlschlag von rev-parse gilt als "kein HEAD".
werkzeug_mutante "R-M1 rev-parse-Fehler als kein HEAD" test-git-kontext.sh \
  '{sub(/elif \[ "\$rc" -ne 1 \] \|\| ! iso git -C "\$1" symbolic-ref -q HEAD >\/dev\/null 2>&1; then/, "elif false; then")} {print}' \
  'FEHL R-M1 rev-parse Exit 128'
# R-M3: Die Vorbereitung laeuft wieder per eval ohne iso.
werkzeug_mutante "R-M3 Vorbereitung ohne iso" test-git-kontext.sh \
  '/^vorbereiten\(\) \{/{print "vorbereiten() { (cd \"$1\" && eval \"$2\"); }"; next} {print}' 'FEHL R-M3 Vorbereitung nicht isoliert'
# R-M4 (N-M1): Die HEAD-Pruefung der Wirkungskontrolle ist abgeschaltet.
werkzeug_mutante "N-M1 HEAD-Pruefung abgeschaltet" test-git-kontext.sh \
  '/\.env danach in HEAD"/{sub(/env_in_liste "\$liste" && grund="\$grund, \$2 \.env danach in HEAD"/, ":")} {print}' 'FEHL N-M1'
# Nachlauf zu #49, M2: Die Wirkungsfaelle fuer zsh laufen in Wahrheit unter bash.
GUARD_LANGE_FAELLE=0 GUARD_KONTEXT=0 GUARD_WIRKUNG_SHELLS="bash zsh" \
  werkzeug_mutante "Wirkungsfaelle: zsh durch bash ersetzt" test-guard.sh \
  '{sub(/zsh -f -c "[$]2"/, "bash -c \"$2\"")} /^VORLAGEN=/{print "VORLAGEN=\"${GUARD%/*}\""; next} {print}' \
  'apply --(c|x)ached, zsh-Glob                   (Befehl selbst scheiterte, zsh)'
# R-M2: Ein Gleichheitsfall hinterlaesst keine Logzeile.
werkzeug_mutante "R-M2 Gleichheitsfall ohne Logzeile" test-verhaltensvergleich.py \
  "$(ersetze '^neu=[$][?]$' vergleich_luecke)" 'Aufrufe ohne Logzeile'

echo
echo "$erkannt erkannt, $blind blind"
[ "$blind" -eq 0 ]
