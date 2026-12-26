#!/usr/bin/env bash
# guard-geschuetzte-daten.sh — PreToolUse-Hook (Bash)
#
# Blockt Versuche, geschuetzte Dateien in die Versionsverwaltung zu bringen.
#
# Prueft die WIRKUNG des Befehls, nicht seinen Wortlaut: bei einem Bulk-Add
# (`git add -A`, `git add .`, `git add -u`, `git commit -am`) taucht der
# Dateiname im Befehl gar nicht auf — genau dort versagt jede textuelle Regel.
# Der Guard misst deshalb mit `git add --dry-run`, was der Befehl tatsaechlich
# stagen wuerde. Gemessen, nicht geschaetzt.
#
# Positivliste (fail-closed): Gemessen wird nur die einfache Form
#   git [-C <pfad>] add|stage|commit …
# (git stage ist dasselbe wie git add) ohne Vorsatz, ohne Quoting im Programmwort; $, Backtick, Backslash und ! nur in
# einfachen Anfuehrungszeichen, in JEDEM Wort, auch in der Commit-Nachricht. Fuer eine
# mehrzeilige Nachricht ist git commit -F - <<'WORT' … WORT der empfohlene Weg: Der Text
# erreicht git ueber stdin und wird nie zu Argumenten (ganz in einfachen Anfuehrungszeichen
# geht sie auch: -m 'Titel<LF>Text'). Eine Zeile mit add/commit besteht nur aus
# solchen Abschnitten, verbunden mit &&, ; oder Zeilenumbruch — kein anderer
# Befehl davor oder danach, kein &, | oder ||. Jede andere Zeile, die git und
# add/commit nennt, sperrt mit Hinweis auf die einfache Form, ebenso git update-index und
# git apply mit --cached/--index/-3 (fuellen den Index, nicht messbar). Der Nutzer dieses Hooks ist
# ein Assistent; er kann umformulieren. Jede Erweiterung eines Shell-Parsers
# oeffnet dagegen neue Luecken.
#
# Einbindung (.claude/settings.json): den Eintrag unter PreToolUse aus
# hooks/settings.json.vorlage uebernehmen, mit "timeout" und "onFailure": "block". Ohne
# onFailure laeuft der Befehl weiter, wenn der Hook nicht startet oder das Zeitlimit reisst
# (hooks/README.md, "Zeitlimit und Abbruch"). Hier steht bewusst kein zweites Beispiel.
#
# Codex liefert dasselbe Eingabeformat (tool_input.command, Exit 2 blockt):
#   .codex/hooks.json — siehe hooks/codex-hooks.json.vorlage
# Beide liefern zusaetzlich cwd: dort laeuft der Befehl, dort gelten seine Pfade.
#
# Als git pre-commit-Hook (fuer jeden Assistenten und fuer Menschen):
#   guard-geschuetzte-daten.sh --staged
# prueft dann, was bereits gestagt ist — siehe hooks/pre-commit.vorlage
#
# Schutzmuster: eine Zeile je glob-Muster, gesucht in dieser Reihenfolge:
# .claude/geschuetzte-pfade, .codex/geschuetzte-pfade, .geschuetzte-pfade
# (Kommentare mit #). Leerraum am Anfang und Ende einer Zeile entfaellt, Leerzeichen im
# Muster zaehlen (kunden daten/*). Fehlt jede davon, gelten die Vorgaben unten.
#
# Rueckgabe: 0 = durchlassen, 2 = blocken (Begruendung nach stderr).

set -uo pipefail

VORGABE_MUSTER=(
  '*.env'
  '.env'
  '.env.*'
  '*.pem'
  '*.key'
  '*.p12'
  '*.pfx'
  'id_rsa*'
  '*secrets*'
  '*credentials*'
  '.herkunft-begriffe'
  '.herkunft-begriffe-infrastruktur'
  'shared/data/*'
  'seed/real/*'
)

modus=hook
[ "${1:-}" = "--staged" ] && modus=staged

# ---------------------------------------------------------------------------
# Gemeinsam: Schutzmuster des Zielrepos laden und Kandidaten pruefen.
# ---------------------------------------------------------------------------
treffer=()
musterdatei=".claude/geschuetzte-pfade"

# pruefe_kandidaten <repo-wurzel> — prueft das Array kand (Pfade relativ zur Wurzel).
pruefe_kandidaten() {
  local wurzel="$1" kandidat zeile pfad basis m muster inhalt
  muster=()
  musterdatei=".claude/geschuetzte-pfade"
  for kandidat in .claude/geschuetzte-pfade .codex/geschuetzte-pfade .geschuetzte-pfade; do
    if [ -f "$wurzel/$kandidat" ]; then musterdatei="$kandidat"; break; fi
  done
  if [ -f "$wurzel/$musterdatei" ]; then
    # Vorhanden, aber nicht lesbar: nicht still auf die Vorgaben zurueckfallen (N-M4).
    inhalt=$(cat -- "$wurzel/$musterdatei" 2>/dev/null) \
      || { echo "BLOCKIERT — Schutzmuster nicht lesbar: $musterdatei" >&2; exit 2; }
    while IFS= read -r zeile || [ -n "$zeile" ]; do
      zeile="${zeile%%#*}"
      # Ohne tr: Scheiterte es, waeren alle Zeilen leer, und der Guard fiele still auf die
      # Vorgaben zurueck (eigene Muster wie kunden-*.csv galten nicht mehr). Die Zeilen sind
      # kurz, der Musterersatz ist hier schnell.
      # Nur Leerraum am Anfang und am Ende (auch CR): Leerzeichen im Muster gehoeren dazu,
      # sonst schuetzt "kunden daten/*" den Ordner nicht.
      zeile="${zeile#"${zeile%%[![:space:]]*}"}"
      zeile="${zeile%"${zeile##*[![:space:]]}"}"
      [ -n "$zeile" ] && muster+=("$zeile")
    done <<< "$inhalt"
  fi
  [ ${#muster[@]} -eq 0 ] && muster=("${VORGABE_MUSTER[@]}")
  [ ${#kand[@]} -eq 0 ] && return 0
  for pfad in "${kand[@]}"; do
    [ -z "$pfad" ] && continue
    basis="${pfad##*/}"
    for m in "${muster[@]}"; do
      # shellcheck disable=SC2053
      if [[ "$pfad" == $m || "$basis" == $m ]]; then
        treffer+=("$pfad")
        break
      fi
    done
  done
}

messfehler() {
  echo "BLOCKIERT — Messung gescheitert ($1); was der Befehl stagen wuerde, ist unbekannt." >&2
  exit 2
}

melde_treffer() {
  [ ${#treffer[@]} -eq 0 ] && exit 0
  {
    if [ "$modus" = staged ]; then echo "BLOCKIERT — geschuetzte Datei im Index:"; else echo "BLOCKIERT — geschuetzte Datei im Arbeitsbaum:"; fi
    for t in "${treffer[@]}"; do echo "  - $t"; done
    echo
    if [ "$modus" = staged ]; then
      echo "Sie liegt bereits im Index — dieser Commit wuerde sie aufnehmen."
      echo "Aus dem Index nehmen: git restore --staged <datei>"
    else
      echo "Dieser Befehl koennte sie der Versionsverwaltung hinzufuegen."
    fi
    echo "Erst .gitignore ergaenzen oder die Datei aus dem Arbeitsbaum nehmen,"
    echo "dann erneut versuchen. Schutzmuster: $musterdatei"
  } >&2
  exit 2
}

# Kandidaten: was der Befehl TATSAECHLICH stagen wuerde — gemessen mit
# `git add --dry-run`, nicht geschaetzt mit `git status`.
#   -u / --update / commit -a  -> nur bereits Verfolgtes
#   alles andere               -> auch Unverfolgtes
# Ohne diese Unterscheidung kommt ein Fehlalarm garantiert: `git add -u` bei
# gleichzeitig herumliegender, unverfolgter .env. Und ein Guard, der grundlos
# blockt, wird abgeschaltet — danach schuetzt er gar nichts mehr.
# messe <ort> <wurzel> <messart> — nutzt mess_optionen und mess_pfade
messe() {
  local ort="$1" wurzel="$2" messart="$3" roh rc kandidaten
  if [ "$messart" = gezielt ]; then
    # Nur die Pfade des Befehls, gemessen dort, wo der Befehl laeuft. Ausgabe
    # ist relativ zur Repo-Wurzel. Fehlt ein Pfad, scheitert der Trockenlauf.
    roh=$(git -C "$ort" add --dry-run ${mess_optionen[@]+"${mess_optionen[@]}"} -- "${mess_pfade[@]}" 2>/dev/null); rc=$?
  elif [ "$messart" = breit_u ]; then
    roh=$(git -C "$wurzel" add -u --dry-run 2>/dev/null); rc=$?
  else
    roh=$(git -C "$wurzel" add -A --dry-run ${mess_optionen[@]+"${mess_optionen[@]}"} 2>/dev/null); rc=$?
  fi
  # Kein Rueckfall auf git status (N-H2): status zeigt ignorierte Dateien nicht, ein
  # add -f waere damit unbemerkt. Scheitert der Trockenlauf, ist nichts gemessen.
  [ "$rc" -eq 0 ] || messfehler "Trockenlauf"
  # Zeilenformat: add 'pfad' / remove 'pfad', Pfade roh und relativ zur Wurzel. git add
  # --dry-run kennt kein -z: Ein Pfad mit Zeilenumbruch erscheint ueber mehrere Zeilen.
  # Deshalb streng: jede Zeile genau in dieser Form, jeder add-Pfad existiert; sonst sperren.
  kand=()
  local zeile pfad
  while IFS= read -r zeile || [ -n "$zeile" ]; do
    case "$zeile" in
      '') ;;
      "add '"*"'")
        pfad="${zeile#add \'}"; pfad="${pfad%\'}"
        [ -e "$wurzel/$pfad" ] || [ -L "$wurzel/$pfad" ] \
          || messfehler "Trockenlauf nicht eindeutig lesbar (Pfad mit Zeilenumbruch?)"
        kand+=("$pfad") ;;
      "remove '"*"'") ;;
      *) messfehler "Trockenlauf nicht eindeutig lesbar (Pfad mit Zeilenumbruch?)" ;;
    esac
  done <<< "$roh"
  pruefe_kandidaten "$wurzel"
}

# ---------------------------------------------------------------------------
# Modus --staged (git pre-commit): was schon im Index liegt.
# ---------------------------------------------------------------------------
if [ "$modus" = staged ]; then
  # Exit 0 nur, wenn eindeutig kein Repo vorliegt (N-M3); jeder andere Fehler sperrt.
  if ! repo_wurzel=$(LC_ALL=C git rev-parse --show-toplevel 2>/dev/null); then
    case "$(LC_ALL=C git rev-parse --show-toplevel 2>&1)" in
      "fatal: not a git repository (or any of the parent directories)"*) exit 0 ;;
    esac
    messfehler "git rev-parse"
  fi
  cd "$repo_wurzel" || messfehler "Wechsel in die Repo-Wurzel"
  # NUL-getrennt: Pfade mit Zeilenumbruch bleiben ein Pfad.
  liste=$(mktemp "${TMPDIR:-/tmp}/guard-staged.XXXXXX") || messfehler "Temp-Datei"
  # Diff-Filter (git-diff(1)): alles, was mit Inhalt im Commit landet.
  #   A hinzugefuegt, C kopiert, M geaendert, R umbenannt (neuer Name),
  #   T Typwechsel (Symlink -> Datei mit Geheimnis, R-H2), U unaufgeloest (git verweigert
  #   den Commit zwar, fail-closed trotzdem), X unbekannt und B Paarung gebrochen
  #   (nur mit -B; fail-closed aufgenommen).
  # Ausgelassen nur D (geloescht): Eine Loeschung bringt keinen Inhalt in den Commit.
  git diff --cached --name-only -z --diff-filter=ACMRTUXB >"$liste" 2>/dev/null \
    || { rm -f "$liste"; messfehler "git diff --cached"; }
  kand=()
  while IFS= read -r -d '' pfad; do kand+=("$pfad"); done <"$liste"
  rm -f "$liste"
  pruefe_kandidaten "$repo_wurzel"
  melde_treffer
fi

# ---------------------------------------------------------------------------
# Hook-Modus: der Werkzeugaufruf kommt als JSON ueber stdin.
# ---------------------------------------------------------------------------
# Bis zur Relevanzentscheidung arbeiten awk, tr, sed, grep und wc. Scheitert eines (fehlt,
# Abbruch, Exit >= 2 bei grep), waere sein Ergebnis leer, und ein leeres Ergebnis heisst dort
# "nichts gefunden": Der Guard liesse durch. Deshalb sperrt jeder Fehlschlag (fail-closed).
# Pipes pruefen den Status ueber pipefail (oben gesetzt) bzw. PIPESTATUS.
werkzeug_fehler() {
  {
    echo "BLOCKIERT — Werkzeug $1 fehlt oder ist gescheitert; ohne sein Ergebnis kein Urteil moeglich."
    echo "Pruefen: command -v $1 — dann erneut versuchen."
  } >&2
  exit 2
}

# passt MUSTER TEXT — grep -E auf TEXT: 0 = Treffer, 1 = kein Treffer, Fehler sperrt. Gewertet
# wird nur der Status von grep, nicht der von printf (grep -q darf frueh enden).
passt() {
  printf '%s' "$2" | grep -qE -- "$1"
  case "${PIPESTATUS[1]}" in
    0) return 0 ;;
    1) return 1 ;;
    *) werkzeug_fehler grep ;;
  esac
}

# jq ist Pflicht — und zwar funktionierendes jq, nicht nur vorhandenes.
# Ohne jq laesst sich die Kommandozeile nicht sauber aus dem Werkzeug-Aufruf
# lesen; der Guard wuerde auf Rohtext raten und im Zweifel nichts finden. Ein
# Guard, der auf einem frisch aufgesetzten Rechner unbemerkt abgeschaltet ist,
# ist schlimmer als keiner — deshalb blockt er hier, statt still durchzulassen.
if ! jq --version >/dev/null 2>&1; then
  {
    echo "BLOCKIERT — Guard nicht einsatzfaehig: jq fehlt oder ist defekt."
    echo "Ohne jq prueft dieser Hook nichts mehr, ohne dass es auffaellt."
    echo "Installieren: brew install jq (macOS) bzw. apt install jq, dann erneut versuchen."
  } >&2
  exit 2
fi

# Auch der Eingabeleser: Liefert cat nur einen Teil und scheitert, koennte ein gueltiger Anfang
# ohne Befehl als harmlos gelten (Codex-Pruefung zu #45, M2).
# Erst nach der jq-Probe: Fehlen beide, nennt die Meldung jq, ohne das nichts geht.
eingabe=$(cat) || werkzeug_fehler cat

# Leere oder unlesbare Eingabe ist kein "kein Befehl": Ein abgeschnittenes JSON oder ein
# Aufruf ohne Daten laesst kein Urteil zu, also sperrt der Guard (fail-closed). Gueltiges
# JSON ohne Befehl (anderes Werkzeug, Feld leer) laeuft durch. Die Leerpruefung laeuft
# ueber tr statt ueber ${eingabe//…}: Musterersatz ist in bash 3.2 bei langen Texten langsam.
# Ohne head: Ein frueh endendes head liesse tr an SIGPIPE scheitern.
inhalt_ohne_leerraum=$(printf '%s' "$eingabe" | tr -d '[:space:]') || werkzeug_fehler tr
if [ -z "$inhalt_ohne_leerraum" ]; then
  echo "BLOCKIERT — leere Eingabe, kein Urteil moeglich." >&2
  exit 2
fi
inhalt_ohne_leerraum=""
if ! befehl=$(printf '%s' "$eingabe" | jq -r '.tool_input.command // empty' 2>/dev/null); then
  echo "BLOCKIERT — Eingabe ist kein lesbares JSON, kein Urteil moeglich." >&2
  exit 2
fi
[ -n "$befehl" ] || exit 0
# Wo der Befehl laeuft: Claude Code und Codex liefern das Feld cwd. Relative
# Pfade im Befehl gelten dort, nicht zwingend im Arbeitsverzeichnis des Hooks.
befehl_ort=$(printf '%s' "$eingabe" | jq -r '.cwd // empty' 2>/dev/null) || werkzeug_fehler jq

# --- Relevanz: ohne Parser, absichtlich grob (fail-closed) -----------------
# Zeilenfortsetzungen (Backslash + Zeilenende) verbinden Shell-Woerter. Die lose
# Kopie ohne " ' \ und in Kleinbuchstaben erkennt auch g"i"t, g\it und GIT
# (macOS startet /usr/bin/GIT: das Dateisystem unterscheidet die Schreibung nicht).
# Nicht ${befehl//\\$'\n'/}: Der Musterersatz ist in bash 3.2 quadratisch (12.000 Bytes mit
# 2.000 Fortsetzungen: 12,5 s, Messung der PM; 49.990 Bytes mit 100 Fortsetzungen: 10,5 s).
# awk arbeitet zeilenweise in linearer Zeit: Endet eine Zeile auf \, entfallen \ und
# Zeilenumbruch. Wie bei der Ersetzung wird jedes Paar nur einmal betrachtet (aus \\ +
# Umbruch wird \). Das angehaengte x schuetzt einen Umbruch am Textende vor der
# Befehlsersetzung; LC_ALL=C, weil \ in UTF-8 nie Teil eines Mehrbytezeichens ist.
# Das zweite x kommt nur, wenn awk gelungen ist (&&): Sonst sperrt der Guard.
zeile=$(printf '%sx' "$befehl" | LC_ALL=C awk '{
  if (NR > 1) printf "%s", (fort ? "" : "\n")
  fort = (substr($0, length($0)) == "\\")
  printf "%s", (fort ? substr($0, 1, length($0) - 1) : $0) }' && printf x) || werkzeug_fehler awk
zeile="${zeile%x}"; zeile="${zeile%x}"
lose_fassung() { printf '%s' "$1" | tr -d "\"'\\\\" | tr '\n\t' '  ' | tr 'A-Z' 'a-z'; }
lose=$(lose_fassung "$zeile") || werkzeug_fehler tr
# Ein $ oder Backtick in einfachen Anfuehrungszeichen ist woertlich und zaehlt nicht. sed
# streicht je Zeile, deshalb auf dem Befehl, wie er dasteht: In einem Kommentar setzt \ am
# Zeilenende die Zeile nicht fort, in der verbundenen Fassung verdeckte ein ' von dort das $
# der naechsten Zeile.
ohne_einfache=$(printf '%s' "$befehl" | sed "s/'[^']*'//g") || werkzeug_fehler sed
# Das gilt nur, wenn die Zeile weder " noch \' enthaelt: Dort kann ein ' selbst woertlich
# sein ("'" oder \'), und das Streichen bis zum naechsten ' verdeckte eine Expansion
# dazwischen. Im Zweifel bleibt die Zeile ganz (fail-closed), kein Quoting-Parser.
case "$zeile" in *\"* | *\\\'*) ohne_einfache="$zeile" ;; esac   # Quote-Zweifel
# Here-Document ohne quotierten Begrenzer (<<EOF): Die Shell expandiert den Text, einfache
# Anfuehrungszeichen darin schuetzen nicht. Quotiert ist ein Begrenzer nur, wenn er ein ', "
# oder \ enthaelt; hier gilt er als quotiert, wenn er damit beginnt, jeder andere als offen.
# Ein - direkt hinter << gehoert zum Operator, jedes weitere und jedes nach Leerraum zum
# Begrenzer (<< -EOF, <<--EOF).
passt "<<([^[:blank:]'\"\\<-]|[[:blank:]]+[^[:blank:]'\"\\]|-[[:blank:]]*[^[:blank:]'\"\\])" "$zeile" && ohne_einfache="$zeile"
expansion=0
case "$ohne_einfache" in *['$`']*) expansion=1 ;; esac
WG='(^|[^a-z0-9_])'
WE='([^a-z0-9_]|$)'
stagewort=0; git_stage=0

# git apply: Positivliste statt Suche nach --cached, --index, -3 und -N. Eine Option kann als
# Abkuerzung (--ca), im Buendel (-q3), aus einem Glob (--c?ched neben einer Datei --cached), aus
# Klammern, Quotes oder einer Variable entstehen; eine Liste dieser Formen bleibt unvollstaendig.
# apply_rest entfernt deshalb die Aufrufe, die VOLLSTAENDIG aus woertlichen, bekannten Teilen
# bestehen; bleibt danach ein git ... apply stehen, zaehlt es als Befehl fuer den Index.
#   apply_rest 1 — nur die unbedenklichen Aufrufe entfernt.
#   apply_rest 2 — dazu entwertet, was erkennbar kein git apply ist: git mit einem anderen
#     Unterbefehl (git pull), ein anderes Programm mit dem Argument apply (kubectl apply),
#     apply als Teil eines Pfads oder Namens (docs/apply.md, nur ohne Expansion und Klammer).
#     Nennt der Befehl alias, entfaellt Stufe 2: git -c alias.a=apply a ist ein git apply.
#   apply_rest 3 — wie 1, vom entfernten Aufruf bleibt das Wort git. Fuer die Suche nach add,
#     commit und stage: In --no-add oder --exclude=add.md sind sie keine Befehle, dahinter
#     (git apply p.patch; hub add .env) zaehlen sie wie bisher.
# Zerlegt wird je Zeile an ; & | und runden Klammern. Das ist kein Parser: Faelschlich getrennt
# wuerde nur innerhalb von Quotes, und ein Stueck mit einem Anfuehrungszeichen passt nie. Nicht
# getrennt wird hinter \, < und > (\; ist ein Argument, >&x eine Umleitung, dahinter geht der
# Aufruf weiter). Eine oeffnende Klammer bleibt am Stueck davor: apply p.patch (--cached) ist in
# zsh ein Glob. Der Anfang muss frei von Vorsaetzen wie xargs sein, die Argumente anhaengen.
apply_rest() {
  printf '%s\n' "$zeile" | LC_ALL=C awk -v stufe="$1" -v woertlich="$2" 'BEGIN {
    B = "[ \t]+"; Z = "[A-Za-z0-9._/+-]"; PFAD = "[A-Za-z0-9._/+]" Z "*"
    VOR = "((if|then|do|else|elif|while|until|!|[{]|command|env|time|exec|nohup)" B ")*"
    GLOBAL = "(" B "(-C" B PFAD "|-c" B "[A-Za-z][A-Za-z0-9.-]*=" Z "*|--no-pager|-P))*"
    # Optionen, die den Index nicht aendern (git apply -h, git 2.50.1). Nicht dabei: --cached,
    # --index, -3/--3way (mit --ours, --theirs, --union), -N/--intent-to-add,
    # --build-fake-ancestor, --unsafe-paths, jede --no-Form ausser --no-add und jede Option, deren
    # Wert als eigenes Wort folgt. - ist der Patch von stdin.
    OPT = "-[Rvqz]|-[pC][0-9]+|-|--(check|stat|numstat|summary|apply|reverse|verbose|quiet|reject" \
      "|recount|unidiff-zero|allow-empty|allow-overlap|no-add|inaccurate-eof|ignore-whitespace" \
      "|ignore-space-change)|--whitespace=[a-z-]+|--(directory|exclude|include)=" Z "+"
    # Umleitungen auf einen woertlichen Pfad; <& steht hier fuer &> (siehe unten).
    UML = "[0-9]?(>>?|<)[ \t]*" PFAD "|[0-9]?>&[0-9]|<&>?[ \t]*" PFAD "|<<-?[ \t]*\047[A-Za-z_]+\047"
    SAUBER = "^[ \t]*" VOR "(" Z "*/)?git" GLOBAL B "apply(" B "(" OPT "|" PFAD "|" UML "))*(" \
      B "--(" B "(" PFAD "|" UML "))*)?[ \t]*$"
    GIT_APPLY = "[Gg][Ii][Tt]" GLOBAL B "apply"
    GIT_ANDERS = "[Gg][Ii][Tt]" GLOBAL B "[A-Za-z0-9][A-Za-z0-9._/-]*([ \t,:;)]|$)"
    PROGRAMM = "^[ \t]*" VOR PFAD B "apply([ \t]|$)"
    PROGRAMM_GIT = "^[ \t]*" VOR "(" Z "*/)?git(.exe)?[ \t]"
  }
  {
    gsub(/&>/, "<\\&")
    gsub(/[^\\<>][;&|]+/, "&\n"); sub(/^[;&|]+/, "&\n")
    gsub(/[^\\][(]+/, "&\n"); sub(/^[(]+/, "&\n"); gsub(/[)]/, "\n)")
    n = split($0, stueck, "\n")
    for (i = 1; i <= n; i++) {
      t = stueck[i]; kern = t; sub(/[;&|]+$/, "", kern)
      if (kern ~ SAUBER) { if (stufe == 3) print "git"; continue }
      if (stufe == 2) {
        gsub(GIT_APPLY, "&\001", t)
        gsub(GIT_ANDERS, " ", t)
        if (t ~ PROGRAMM && tolower(t) !~ PROGRAMM_GIT) sub(/apply/, "", t)
        if (woertlich) { gsub(/\/apply/, "", t); gsub(/apply[._\/-][A-Za-z0-9]/, "", t) }
      }
      print t
    }
  }'
}
# Laenge in Bytes, auch fuer die Laengengrenze unten. Ueber LAENGE_MAX wird nicht zerlegt (1 MB
# mit 340.000 Trennzeichen: 13 s, ein Hook im Zeitlimit schuetzt nicht): Ein git ... apply zaehlt
# dann ohne Pruefung, und die Laengengrenze sperrt.
LAENGE_MAX=50000
laenge=$(printf '%s' "$befehl" | wc -c) || werkzeug_fehler wc
laenge="${laenge//[!0-9]/}"
[ -n "$laenge" ] || werkzeug_fehler wc
APPLY_WORT="${WG}git[^a-z0-9_](.*[^a-z0-9_])?apply"
lose_stage="$lose"
if passt "${APPLY_WORT}${WE}" "$lose" && [ "$laenge" -gt "$LAENGE_MAX" ]; then
  git_stage=1
elif passt "${APPLY_WORT}${WE}" "$lose"; then
  woertlich=1
  case "$zeile" in *['$`{']*) woertlich=0 ;; esac
  stufe=2
  case "$lose" in *alias*) stufe=1 ;; esac
  rest_apply=$(apply_rest "$stufe" "$woertlich") || werkzeug_fehler awk
  rest_apply=$(lose_fassung "$rest_apply") || werkzeug_fehler tr
  passt "${APPLY_WORT}${WE}" "$rest_apply" && git_stage=1
  # Zweite, unabhaengige Pruefung: apply mit einer Indexoption irgendwo hinter git, auch wo
  # Stufe 2 git einem anderen Unterbefehl zuordnet (git config alias.a apply; git a --cached).
  rest_apply=$(apply_rest 1 "$woertlich") || werkzeug_fehler awk
  rest_apply=$(lose_fassung "$rest_apply") || werkzeug_fehler tr
  passt "${APPLY_WORT}[^a-z0-9_](.*[^a-z0-9_-])?(--(ca|ind|3)|-[^[:space:]-]*3|-[^[:space:]]*[{])" "$rest_apply" && git_stage=1
  # Nur ohne Expansion: Neben $ oder Backtick koennte ein Wort aus dem Aufruf weiterverwendet werden.
  if [ "$expansion" -eq 0 ]; then
    lose_stage=$(apply_rest 3 "$woertlich") || werkzeug_fehler awk
    lose_stage=$(lose_fassung "$lose_stage") || werkzeug_fehler tr
  fi
fi
# Befehle, die Inhalt aus dem Arbeitsbaum oder einem Patch in den Index bringen (Inventar:
# hooks/README.md, "Grenzen"). stage ist dasselbe wie add. Die Option --stage (git ls-files
# --stage) zaehlt nicht.
passt "${WG}(add|commit)${WE}" "$lose_stage" && stagewort=1
passt "${WG}git[^a-z0-9_](.*[^a-z0-9_])?(add|commit|update-index)${WE}" "$lose_stage" && git_stage=1
passt "${WG}git[^a-z0-9_](.*([^a-z0-9_-]|[^-]-))?stage${WE}" "$lose_stage" && git_stage=1

# Einfache Anfuehrungszeichen ueber mehrere Zeilen: Hinter der ersten Zeile mit ungerader Zahl
# von ' ist nicht sicher, ob eine Zeile innen oder aussen beginnt. Wurde dort ein $ oder
# Backtick mitgestrichen, kann es eine Expansion sein. Kein Nachzaehlen ueber Zeilen hinweg
# (Kommentare und Here-Documents enthalten einzelne '), sondern Sperre. Sie gilt auch, wenn schon
# eine Expansion zaehlt: Die breite Messung sieht weder ignorierte Dateien (git add -f) noch
# solche, die der Befehl erst anlegt, und darf diese Sperre deshalb nicht ersetzen. Nur ein
# Befehl fuer den Index (git_stage) kommt hier vorbei: Er wird unten vollstaendig zerlegt oder
# gesperrt (git commit -F - <<'EOF' mit einem Apostroph im Text bleibt so moeglich).
if [ "$git_stage" -eq 0 ]; then
  verdeckt=$(printf '%s\n' "$befehl" | LC_ALL=C awk '{
    if (unsicher) {
      rest = $0; gsub(/\047[^\047]*\047/, "", rest); ganz = $0
      if (gsub(/[$`]/, "", ganz) > gsub(/[$`]/, "", rest)) fund = 1
    }
    if (gsub(/\047/, "") % 2) unsicher = 1 } END { print fund + 0 }') || werkzeug_fehler awk
  if [ "$verdeckt" != 0 ]; then
    {
      echo "BLOCKIERT — einfache Anfuehrungszeichen ueber mehrere Zeilen mit \$ oder Backtick: nicht sicher zerlegbar."
      echo "Den Befehl in einzelne Aufrufe aufteilen oder den mehrzeiligen Text in eine Datei auslagern."
    } >&2
    exit 2
  fi
fi
# Weder git mit einem Befehl fuer den Index noch eine Expansion: nichts zu pruefen.
[ "$git_stage" -eq 1 ] || [ "$expansion" -eq 1 ] || exit 0

# --- Laengengrenze vor dem Zerlegen ------------------------------------------
# Die Zerlegung laeuft in bash; ihre Dauer waechst mit der Laenge. Was laenger als
# LAENGE_MAX Bytes ist, wird nicht zerlegt, sondern gesperrt, mit Hinweis auf den
# kurzen Weg. Gezaehlt wird in Bytes (wc -c), nicht in Zeichen: Das haengt nicht von
# der Spracheinstellung ab. (LAENGE_MAX und laenge: siehe oben, vor git apply.)
if [ "$laenge" -gt "$LAENGE_MAX" ]; then
  {
    echo "BLOCKIERT — Befehl mit $laenge Bytes ist laenger als $LAENGE_MAX Bytes und wird nicht geprueft."
    echo "Den Befehl kuerzen oder aufteilen. Eine Commit-Nachricht gehoert in ein Here-Document"
    echo "(git commit -F - <<'EOF' … EOF); laengeren Text in eine Datei im Repo legen und"
    echo "die Datei getrennt mit git add aufnehmen."
  } >&2
  exit 2
fi

case "$befehl_ort" in
  /*) [ -d "$befehl_ort" ] || { echo "BLOCKIERT — cwd ist kein vorhandenes Verzeichnis." >&2; exit 2; } ;;
  *) echo "BLOCKIERT — cwd fehlt oder ist ungueltig." >&2; exit 2 ;;
esac

kontext_fehler() {
  {
    echo "BLOCKIERT — Git-Zielkontext nicht sicher aufloesbar."
    echo "Bitte git -C mit einem vorhandenen, woertlichen Verzeichnis eines Repos als eigenen"
    echo "Aufruf ohne vorgeschaltete Befehle ausfuehren."
  } >&2
  exit 2
}

positivliste_sperre() {
  {
    echo "BLOCKIERT — Befehl mit git add/commit ist kein einfacher git-Befehl."
    echo "Nicht messbar und deshalb gesperrt: git update-index und git apply mit --cached, --index,"
    echo "-3, -N oder einem Argument, das nicht woertlich feststeht (Quotes, Globs, \$, Klammern,"
    echo "abgekuerzte oder gebuendelte Optionen). Stattdessen: git apply <datei.patch>, Optionen"
    echo "einzeln und ausgeschrieben, Pfad nur aus A-Z a-z 0-9 . _ / + -; dann git add <pfad>."
    echo "Gemessen wird nur: git [-C <pfad>] add|stage|commit … — ohne Vorsatz (VAR=…, env,"
    echo "command, cd …), ohne Quoting im Programmnamen. In einer Zeile mit add/commit steht"
    echo "kein anderer Befehl (auch kein git status/log, kein Filter) und kein &, | oder ||."
    echo "\$, Backtick, Backslash und ! nur in einfachen Anfuehrungszeichen, in jedem Wort,"
    echo "auch in der Commit-Nachricht: git commit -m 'Preis \$5'."
    echo "Pfade (auch bei -C) nur aus A-Z a-z 0-9 . _ / + @ , - und den Globs * ? [ ],"
    echo "oder ganz in EINEM Paar einfacher Anfuehrungszeichen: git add 'a=b.md'."
    echo "Globs nur hinter --: git add -- *.md. Kein -t/--template, kein --interactive/--patch."
    echo "Mehrzeilige Nachricht nur ueber stdin, nicht per -m \"\$(cat <<'EOF' …)\":"
    echo "  git commit -F - <<'EOF'"
    echo "  Titel"
    echo "  EOF"
    echo "(Begrenzer aus A-Z und _, quotiert)."
    echo "Bitte git add/git commit als eigenen Aufruf ohne vorgeschaltete Befehle ausfuehren."
    echo "Einfache Form: git add <pfad>"
    echo "Verzeichnis per git -C <pfad>. Text, der git add/commit nur nennt, bitte in eine"
    echo "Datei auslagern."
  } >&2
  exit 2
}

# --- Zerlegung (Positivliste) ----------------------------------------------
# zerlege_zeile BEFEHL — Woerter und Operatoren, nichts wird ausgefuehrt.
# Ergebnis: tok (Wort bzw. Operator), art (Merkmale), Rueckgabe 1 = nicht lesbar.
# art: op = Operator (; && || | & NL), r = harmlose Umleitung, hd = Here-Document
# mit quotiertem Begrenzer; sonst Merkmale eines Wortes:
#   w = nur unquotierte sichere Zeichen   q = Anfuehrungszeichen
#   g = unquotierter Glob (* ? [ ])       s = ( ) { } \ ` $ in Anfuehrungszeichen
#   d = $name in doppelten Anfuehrungszeichen
# Zu jedem Wort steht zusaetzlich seine Rohform (roh_t), so wie es in der Zeile steht.
# Pfadwoerter prueft pfad_zeichen_ok auf dieser Rohform (Zeichen-Positivliste).
# Alles andere — $ und Backtick ohne Quotes, $( ${ und Backtick in "…", $'…',
# Klammern, Bloecke, Backslash, andere Umleitungen — ist nicht lesbar. Eine Ausnahme
# fuer -m "$(cat <<'EOF' … )" gibt es nicht mehr (R-H1, Fixrunde 8): Sie befreite das
# ganze zusammengesetzte Wort, "$(cat …)""$@" wurde zu mehreren Argumenten.
UMLEITUNGEN="2>&1 1>&2 >&2 &>/dev/null 1>/dev/null 2>/dev/null >/dev/null"
DQ_HALT='["\\$`]'
SONDER_MUSTER='*[$`(){}\\]*'
KLAMMER_MUSTER='*[(){}]*'
# Begrenzer von Here-Documents: nur Grossbuchstaben und _ (ausgeschrieben, ohne Bereiche).
HD_ZEICHEN='ABCDEFGHIJKLMNOPQRSTUVWXYZ_'

# Fenster (Laufzeit): rest ist ein Ausschnitt von hoechstens etwa FENSTER Zeichen, fern der
# noch nicht gelesene Teil. Jeder Schritt kopiert rest; mit der ganzen Zeile waere das
# quadratisch in ihrer Laenge. nachladen haengt den naechsten Block an rest UND an mark, so
# bleibt "verbraucht = mark minus rest" richtig. Wer weiter vorausschauen muss (Begrenzer,
# Zeilenende, schliessendes Anfuehrungszeichen), laedt nach, bis das Gesuchte im Fenster
# steht oder nichts mehr kommt: Die Entscheidung haengt so nicht von der Fenstergroesse ab.
# FENSTER_MIN deckt die festen Vorausschauen ab (laengste: &>/dev/null plus ein Zeichen);
# zu Beginn jedes Schritts stehen mindestens so viele Zeichen im Fenster, solange es mehr gibt.
FENSTER=512
FENSTER_MIN=128
nachladen() { # Rueckgabe 1 = nichts mehr zu laden
  [ -n "$fern" ] || return 1
  local stueck="${fern:0:$FENSTER}"
  rest="$rest$stueck"; mark="$mark$stueck"; fern="${fern:$FENSTER}"
  return 0
}
# lade_bis MUSTER — laedt nach, bis rest auf das case-Muster passt oder nichts mehr kommt.
lade_bis() {
  while :; do
    # shellcheck disable=SC2254  # Muster absichtlich unquotiert
    case "$rest" in $1) return 0 ;; esac
    nachladen || return 0
  done
}

merk_dazu() { case "$merk" in *"$1"*) ;; *) merk="$merk$1" ;; esac; }
wort_beginnen() { if [ "$begonnen" -eq 0 ]; then begonnen=1; merk=""; fi; }
# Puffer: Ein Wort waechst oft zeichenweise (jedes $, \", * ist ein eigener Schritt). bash 3.2
# kopiert bei wort="$wort$x" den ganzen bisherigen Text; ein Wort aus rund 50.000 Schritten
# ($ in doppelten Anfuehrungszeichen) brauchte damit ueber 60 s. Angehaengt wird an kurze
# Puffer (bw bu ba br), die ab PUFFER_MAX Zeichen in die langen Variablen wandern; so bleibt
# jede Kopie kurz.
PUFFER_MAX=1024
puffer_leeren() { wort="$wort$bw"; unq="$unq$bu"; aq="$aq$ba"; roh="$roh$br"; bw=""; bu=""; ba=""; br=""; }
wort_ende() {
  if [ "$begonnen" -eq 1 ]; then
    puffer_leeren
    tok+=("$wort"); art+=("${merk:-w}"); roh_t+=("$roh"); unq_t+=("$unq"); aq_t+=("$aq")
    wort=""; merk=""; roh=""; unq=""; aq=""; begonnen=0
  fi
}
op_dazu() { wort_ende; tok+=("$1"); art+=(op); roh_t+=("$1"); unq_t+=(""); aq_t+=(""); }

umleitung() { # nur am Wortanfang; Rueckgabe 0 = verbraucht
  local r teil d
  for r in $UMLEITUNGEN; do
    case "$rest" in
      "$r" | "$r"[' '$'\t'$'\n'';&|']*) tok+=("$r"); art+=(r); roh_t+=("$r"); unq_t+=(""); aq_t+=(""); rest="${rest:${#r}}"; return 0 ;;
    esac
  done
  case "$rest" in
    "<<'"*)
      # Positivliste (H1): genau <<'WORT' mit WORT aus A-Z und _, danach Leerzeichen,
      # Tab oder Zeilenende. 'EOF'#x waere fuer die Shell der Begrenzer EOF#x.
      [ -z "$hd" ] || return 1
      lade_bis "<<\'*\'?*"
      teil="${rest#<<\'}"
      d="${teil%%\'*}"
      case "$d" in '' | *[!$HD_ZEICHEN]*) return 1 ;; esac
      case "$teil" in "$d'" | "$d'"[' '$'\t'$'\n']*) ;; *) return 1 ;; esac
      hd="$d"; tok+=("<<$d"); art+=(hd); roh_t+=("<<$d"); unq_t+=(""); aq_t+=(""); rest="${teil:$((${#d} + 1))}"; return 0 ;;
  esac
  return 1
}

# Schrittgrenze: Jeder Durchlauf der Zerlegung kostet in bash 3.2 rund 0,1 ms (gemessen unter
# macOS), auch bei kleinem Fenster. Text in Laeufen (Woerter, Text in Anfuehrungszeichen, Zeilen
# eines Here-Documents) braucht wenige Schritte; jedes $, \", Globzeichen oder kurze Wort
# ist ein eigener. Ueber SCHRITTE_MAX bricht die Zerlegung ab, und eine Zeile mit add/commit
# wird gesperrt, statt das Zeitlimit zu reissen.
SCHRITTE_MAX=6000
zu_viele_schritte=0
schritt() {
  schritte=$((schritte + 1))
  [ "$schritte" -le "$SCHRITTE_MAX" ] && return 0
  zu_viele_schritte=1; return 1
}
zerlege_zeile() {
  local zeile_rest="$1" lauf schritte=0
  rest=""; fern="$zeile_rest"; wort=""; merk=""; begonnen=0; hd=""; roh=""; unq=""; aq=""; mark=""
  bw=""; bu=""; ba=""; br=""
  tok=(); art=(); roh_t=(); unq_t=(); aq_t=()
  while :; do
    # Was seit dem letzten Durchlauf verbraucht wurde, gehoert zur Rohform des Wortes.
    if [ "$begonnen" -eq 1 ]; then br="$br${mark:0:$((${#mark} - ${#rest}))}"; fi
    [ "${#br}" -lt "$PUFFER_MAX" ] && [ "${#bw}" -lt "$PUFFER_MAX" ] || puffer_leeren
    while [ "${#rest}" -lt "$FENSTER_MIN" ] && nachladen; do :; done
    mark="$rest"
    schritt || return 1
    [ -n "$rest" ] || break
    case "$rest" in
      [' '$'\t']*) wort_ende; rest="${rest:1}" ;;
      $'\n'*)
        op_dazu NL; rest="${rest:1}"
        if [ -n "$hd" ]; then
          # Here-Document-Text bis zur Zeile, die genau der Begrenzer ist.
          while :; do
            schritt || return 1
            lade_bis $'*\n*'
            [ -n "$rest" ] || return 1
            lauf="${rest%%$'\n'*}"
            if [ "$lauf" = "$hd" ]; then rest="${rest:${#lauf}}"; break; fi
            case "$rest" in *$'\n'*) rest="${rest:$((${#lauf} + 1))}" ;; *) return 1 ;; esac
          done
          hd=""
        fi ;;
      ';;'* | '|&'*) return 1 ;;
      '&&'* | '||'*) op_dazu "${rest:0:2}"; rest="${rest:2}" ;;
      ';'* | '|'*) op_dazu "${rest:0:1}"; rest="${rest:1}" ;;
      '&'*)
        if [ "$begonnen" -eq 0 ] && umleitung; then continue; fi
        op_dazu '&'; rest="${rest:1}" ;;
      '#'*)
        if [ "$begonnen" -eq 1 ]; then
          # Mitten im Wort ist # kein Kommentar (bash), unter zsh mit EXTENDED_GLOB
          # aber ein Musterzeichen (.e#nv trifft .env). Teil des Wortes; in Pfadwoertern
          # sperrt die Zeichen-Positivliste.
          bw="$bw#"; bu="$bu#"; ba="$ba#"; rest="${rest:1}"
        else
          lade_bis $'*\n*'
          lauf="${rest%%$'\n'*}"; rest="${rest:${#lauf}}"   # Kommentar bis Zeilenende
        fi ;;
      [0-9]*)
        if [ "$begonnen" -eq 0 ] && umleitung; then continue; fi
        lauf="${rest%%[!A-Za-z0-9._/@+,=:%~^!-]*}"
        wort_beginnen; bw="$bw$lauf"; bu="$bu$lauf"; ba="$ba$lauf"; rest="${rest:${#lauf}}" ;;
      '<'* | '>'*)
        if [ "$begonnen" -eq 0 ] && umleitung; then continue; fi
        return 1 ;;
      "'"*)
        lade_bis "?*\'*"
        lauf="${rest:1}"
        case "$lauf" in *"'"*) ;; *) return 1 ;; esac
        lauf="${lauf%%\'*}"
        wort_beginnen; merk_dazu q
        case "$lauf" in $SONDER_MUSTER) merk_dazu s ;; esac
        bw="$bw$lauf"; rest="${rest:$((${#lauf} + 2))}" ;;
      '"'*)
        wort_beginnen; merk_dazu q
        rest="${rest:1}"
        while :; do
          schritt || return 1
          [ "${#bw}" -lt "$PUFFER_MAX" ] || puffer_leeren
          lade_bis "*$DQ_HALT??*"
          lauf="${rest%%$DQ_HALT*}"
          case "$lauf" in $KLAMMER_MUSTER) merk_dazu s ;; esac
          bw="$bw$lauf"; ba="$ba$lauf"; rest="${rest:${#lauf}}"
          case "$rest" in
            '"'*) rest="${rest:1}"; break ;;
            '\'*) merk_dazu s; bw="$bw${rest:1:1}"; ba="$ba\\${rest:1:1}"; rest="${rest:2}" ;;
            '$('* | '${'*) return 1 ;;
            '$'*) merk_dazu d; bw="$bw\$"; ba="$ba\$"; rest="${rest:1}" ;;
            *) return 1 ;;   # Backtick oder kein schliessendes "
          esac
        done ;;
      [A-Za-z._/@+,=:%~^!-]*)
        # Auch = ~ ^ ! : % sind hier Wortzeichen; ob ein Wort als PFAD taugt, entscheidet
        # allein pfad_zeichen_ok (Zeichen-Positivliste auf der Rohform).
        lauf="${rest%%[!A-Za-z0-9._/@+,=:%~^!-]*}"
        wort_beginnen; bw="$bw$lauf"; bu="$bu$lauf"; ba="$ba$lauf"; rest="${rest:${#lauf}}" ;;
      ['*?']* | '['* | ']'*)
        wort_beginnen; merk_dazu g; bw="$bw${rest:0:1}"; bu="$bu${rest:0:1}"; ba="$ba${rest:0:1}"; rest="${rest:1}" ;;
      *) return 1 ;;
    esac
  done
  [ -z "$hd" ] || return 1
  wort_ende
  return 0
}

# --- Abschnitte (getrennt an ; && || | & Zeilenumbruch) ---------------------
# Gemessen wird vor der ganzen Zeile. Das stimmt nur, wenn ausser add/commit nichts
# in der Zeile laeuft: Auch ein "lesender" Befehl kann vorher schreiben
# (git log --output=.env, sort -o .env), und bei & oder | laufen Abschnitte
# gleichzeitig. Deshalb besteht eine Zeile mit add/commit NUR aus add/commit-
# Abschnitten, verbunden mit &&, ; oder Zeilenumbruch. Eine Optionsliste je
# Lesebefehl waere die naechste Parser-Flaeche mit neuen Luecken.
# Zeilen ohne add/commit messen nichts; dort gelten diese git-Befehle und Filter
# hinter einer Pipe als lesbar (sonst sperrt die Relevanzpruefung git + add).
OHNE_STAGE=" status diff log show rev-parse ls-files fetch remote branch tag describe shortlog push pull checkout switch merge rebase stash restore reset "
FILTER=" head tail grep wc cat sort uniq cut "
STAGE_OPS=" && ; NL "

literal_ok() { # Wort j in w/f: keine Expansion, keine Sonderzeichen, kein GIT_
  case "${f[$1]}" in *d* | *s*) return 1 ;; esac
  case "${w[$1]}" in *GIT_*) return 1 ;; esac
  return 0
}

# Eine Pfadangabe, die gezielt gemessen werden darf: woertlich, ohne
# git-Pathspec-Magie (:/, :(glob)…), ohne Platzhalter, nicht "." und nicht leer.
# Ausnahme: Nach einem gelesenen `git -C <pfad>` gilt "." als messbar. Dann
# misst der Guard ohnehin im Zielverzeichnis, und "." ist genau dieses.
gezielt_messbar() {
  case "$1" in
    .) [ "$mit_c" -eq 1 ] && return 0; return 1 ;;
    '' | :* | *[*?[]*) return 1 ;;
  esac
  return 0
}

# Zeichen-Positivliste fuer Pfadwoerter (add/commit-Pfade und -C), auf der Rohform:
#   unquotiert nur A-Z a-z 0-9 . _ / + @ , - und die Globs * ? [ ] (breit gemessen), oder
#   ganz in EINEM Paar einfacher Quotes, innen nur druckbares ASCII ohne ' (woertlich).
# Alles andere sperrt: = ~ ^ # ! { } $ : % Backslash, doppelte Quotes, Quote-Verkettung
# (""=x, a"b"), Nicht-ASCII, Steuerzeichen. So entfaellt die Frage, welche Expansion
# bash oder zsh an welcher Stelle anwendet (=name, ~, extendedglob, Brace …).
PFAD_ZEICHEN='][ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._/+@,*?-'
DRUCKBAR=']'' !"#$%&()*+,./0123456789:;<=>?@ABCDEFGHIJKLMNOPQRSTUVWXYZ[\\^_`abcdefghijklmnopqrstuvwxyz{|}~-'
pfad_zeichen_ok() {
  local LC_ALL=C
  local r="${rw[$1]}" innen
  case "$r" in
    "'"*"'")
      innen="${r:1:$((${#r} - 2))}"
      case "$innen" in *"'"*) return 1 ;; esac
      # Nur druckbares ASCII (Leerzeichen bis ~), also auch kein Zeilenumbruch. Die Menge ist
      # ausgeschrieben, ohne Bereich: Ein Bereich haengt von der Spracheinstellung ab. Frueher
      # lief tr in einer Subshell je Wort (3.843 quotierte Woerter: 28 s, jetzt 4,2 s), und
      # $(…) verlor einen Zeilenumbruch am Ende; dafuer gab es eine eigene Pruefung.
      # LC_ALL=C (lokal, nur fuer diese Funktion): Dann ist jedes Byte ein Zeichen, und jedes
      # Byte ab 0x80 faellt aus der Menge. In anderen Spracheinstellungen ordnete bash
      # Mehrbytefolgen der Menge zu (ja_JP.SJIS: 'probe-\u0780.md' kam durch, Codex 22.12.).
      case "$innen" in *[!$DRUCKBAR]*) return 1 ;; esac ;;
    '' | *[!$PFAD_ZEICHEN]*) return 1 ;;
    *) return 0 ;;
  esac
}

# expansion_frei_alle — fuer JEDES Wort des Abschnitts (Programmwort, Option, Datenwert,
# Pfad, -C-Ziel): $, Backtick, Backslash und ! nur innerhalb einfacher Quotes (N-H1,
# Ebenenwechsel). Damit gibt es keine Parameter-, Befehls- oder Arithmetikexpansion
# und kein "$@" mehr, das zu mehreren Argumenten wird. Ohne Ausnahme (R-H1): Text mit
# Sonderzeichen kommt per -F - <<'WORT' ueber stdin, nie als Argument.
expansion_frei_alle() {
  local i
  for ((i = 0; i < n; i++)); do
    case "${aqv[$i]}" in *'$'* | *'`'* | *'\'* | *'!'*) return 1 ;; esac
  done
  return 0
}

# glob_frei j — keine unquotierten Muster-Zeichen (Glob * ? [ ], zsh extendedglob # ^ ~).
# Ein solches Wort kann die Shell in mehrere Woerter oder in Optionen verwandeln (H2:
# git add * mit einer Datei namens -f). Zulaessig nur in Pfadwoertern hinter --.
glob_frei() {
  case "${uq[$1]}" in *[][*?#^~]*) return 1 ;; esac
  return 0
}

# einfach_quotiert j — ganz in einem Paar einfacher Quotes, druckbares ASCII (M2):
# woertlich in bash und zsh, literal_ok gilt dafuer nicht.
einfach_quotiert() {
  case "${rw[$1]}" in "'"*) pfad_zeichen_ok "$1" ;; *) return 1 ;; esac
}

pfad_dazu() { # Wort j als Pfad; Rueckgabe 1 = Zeichen ausserhalb der Positivliste
  pfad_zeichen_ok "$1" || return 1
  # Pathspec-Magie (:/, :(glob) …) auch in Anfuehrungszeichen: sperren.
  case "${w[$1]}" in :*) return 1 ;; esac
  case "${f[$1]}" in *g*) breit=1 ;; esac
  gezielt_messbar "${w[$1]}" || breit=1
  mess_pfade+=("${w[$1]}")
}

lies_add() { # ab Wort j; setzt a_messart, mess_optionen, mess_pfade
  local j=$1 a b k nach_dd=0 nur_verfolgt=0 alle=0 zwang=0
  breit=0
  expansion_frei_alle || return 1
  for ((; j < n; j++)); do
    einfach_quotiert "$j" || literal_ok "$j" || return 1
    a="${w[$j]}"
    if [ "$nach_dd" -eq 0 ]; then
      # H2: vor -- kein unquotierter Glob; er koennte Optionen erzeugen (Datei -f).
      glob_frei "$j" || return 1
      case "$a" in
        --) nach_dd=1; continue ;;
        --force) zwang=1; continue ;;
        --update) nur_verfolgt=1; continue ;;
        --all | --no-ignore-removal) alle=1; continue ;;
        --verbose | --dry-run | --intent-to-add) continue ;;
        --*) return 1 ;;   # --pathspec-from-file, -p … : nicht messbar
        -?*)
          b="${a#-}"
          for ((k = 0; k < ${#b}; k++)); do
            case "${b:k:1}" in
              f) zwang=1 ;;
              u) nur_verfolgt=1 ;;
              A) alle=1 ;;
              v | n | N) ;;
              *) return 1 ;;
            esac
          done
          continue ;;
      esac
    fi
    pfad_dazu "$j" || return 1
  done
  if [ "$alle" -eq 1 ] || [ "$breit" -eq 1 ] || [ "${#mess_pfade[@]}" -eq 0 ]; then
    if [ "$nur_verfolgt" -eq 1 ] && [ "$alle" -eq 0 ]; then a_messart=breit_u; else a_messart=breit_A; fi
  else
    a_messart=gezielt
    [ "$nur_verfolgt" -eq 1 ] && mess_optionen+=(-u)
  fi
  # -f nimmt auch Ignoriertes auf — gezielt wie breit.
  [ "$zwang" -eq 1 ] && mess_optionen+=(-f)
  return 0
}

lies_commit() { # ab Wort j; Nachricht, Datei, Autor und Vorlage-Commit sind Daten
  local j=$1 a b k nach_dd=0 wert=0 alle=0 stdin_nachricht=0
  breit=0
  expansion_frei_alle || return 1
  for ((; j < n; j++)); do
    # Datenargument: wird nicht entquotet und nicht ausgewertet.
    # Auch Datenwerte ohne unquotierten Glob: -m * zerfiele in mehrere Woerter (H2).
    if [ "$wert" -eq 1 ]; then wert=0; glob_frei "$j" || return 1; continue; fi
    if [ "$wert" -eq 2 ]; then wert=0; glob_frei "$j" && literal_ok "$j" || return 1; continue; fi
    # -F/--file nur mit - (Nachricht aus dem Here-Document), nie aus einer Datei (H4).
    if [ "$wert" -eq 3 ]; then
      wert=0; [ "${w[$j]}" = - ] && [ "${f[$j]}" = w ] || return 1; stdin_nachricht=1; continue
    fi
    if [ "$nach_dd" -eq 1 ]; then
      einfach_quotiert "$j" || literal_ok "$j" || return 1
      pfad_dazu "$j" || return 1; continue
    fi
    glob_frei "$j" || return 1
    a="${w[$j]}"
    case "$a" in
      --message=* | --author=* | --reuse-message=* | --reedit-message=*) continue ;;
      --file=-) stdin_nachricht=1; continue ;;
      --file=*) return 1 ;;
      -[!-]*)
        # Kurzoptionen; ein angehaengter Wert von m F C c ist Daten.
        b="${a#-}"
        for ((k = 0; k < ${#b}; k++)); do
          case "${b:k:1}" in
            a) alle=1 ;;
            q | v | s | n | e | o | i | z) ;;
            m | C | c) [ $((k + 1)) -lt ${#b} ] || wert=1; break ;;
            F)
              if [ $((k + 1)) -lt ${#b} ]; then
                [ "${b:$((k + 1))}" = - ] || return 1; stdin_nachricht=1
              else wert=3; fi
              break ;;
            S | u) literal_ok "$j" || return 1; break ;;
            *) return 1 ;;
          esac
        done
        continue ;;
    esac
    einfach_quotiert "$j" || literal_ok "$j" || return 1
    case "$a" in
      --) nach_dd=1 ;;
      --all) alle=1 ;;
      --file) wert=3 ;;
      --message | --author | --reuse-message | --reedit-message) wert=1 ;;
      --date | --cleanup | --trailer | --fixup | --squash) wert=2 ;;
      --date=* | --cleanup=* | --trailer=* | --fixup=* | --squash=* | \
        --gpg-sign=* | --untracked-files=*) ;;
      --quiet | --verbose | --signoff | --no-signoff | --no-verify | --verify | --amend | \
        --no-edit | --edit | --allow-empty | --allow-empty-message | --dry-run | --short | \
        --branch | --porcelain | --long | --null | --status | --no-status | --reset-author | \
        --no-post-rewrite | --only | --include | --no-gpg-sign | --gpg-sign | --untracked-files) ;;
      -*) return 1 ;;   # --pathspec-from-file und Unbekanntes: nicht messbar
      *) pfad_dazu "$j" || return 1 ;;
    esac
  done
  # Option ohne Wert am Ende (git commit -m): nicht lesbar.
  [ "$wert" -eq 0 ] || return 1
  # Nachricht von stdin nur mit Here-Document im selben Abschnitt (N-L1); heredoc ist
  # die lokale Variable aus abschnitt_lesen.
  [ "$stdin_nachricht" -eq 0 ] || [ "$heredoc" -eq 1 ] || return 1
  # commit stagt nur bereits Verfolgtes: mit -a alles, mit Pfaden diese Pfade.
  if [ "$alle" -eq 1 ] || [ "$breit" -eq 1 ]; then a_messart=breit_u
  elif [ "${#mess_pfade[@]}" -gt 0 ]; then mess_optionen+=(-u); a_messart=gezielt
  else a_messart=keine
  fi
  return 0
}

# abschnitt_lesen <start> <ende> <nach_pipe> — liest einen Abschnitt.
# Setzt a_unter (Unterbefehl, "" leer, "|filter"), a_ort, a_messart.
abschnitt_lesen() {
  local s=$1 e=$2 pipe=$3 i j ziel heredoc=0 umleitung=0
  w=(); f=(); rw=(); uq=(); aqv=(); mess_optionen=(); mess_pfade=()
  a_unter=""; a_ort="$befehl_ort"; a_messart=keine; mit_c=0
  for ((i = s; i < e; i++)); do
    case "${art[$i]}" in
      r) umleitung=1; continue ;;
      hd) heredoc=1; continue ;;
    esac
    w+=("${tok[$i]}"); f+=("${art[$i]}"); rw+=("${roh_t[$i]}"); uq+=("${unq_t[$i]}"); aqv+=("${aq_t[$i]}")
  done
  n=${#w[@]}
  if [ "$n" -eq 0 ]; then
    # Ein Abschnitt nur aus einer Umleitung (`; >/dev/null`) ist nicht leer: Was die Shell
    # daraus macht, haengt von ihr ab (zsh: NULLCMD). In add/commit-Zeilen sperrt er.
    [ "$umleitung" -eq 0 ] || { a_unter='<umleitung>'; return 0; }
    [ "$heredoc" -eq 0 ]; return
  fi
  if [ "${w[0]}" != git ] || [ "${f[0]}" != w ]; then
    # Nur lesende Filter hinter einer Pipe; alles andere ist ein Vorsatz.
    [ "$pipe" -eq 1 ] && [ "$heredoc" -eq 0 ] && [ "${f[0]}" = w ] || return 1
    case "$FILTER" in *" ${w[0]} "*) ;; *) return 1 ;; esac
    for ((j = 1; j < n; j++)); do literal_ok "$j" || return 1; done
    a_unter='|filter'; return 0
  fi
  j=1
  while [ "$j" -lt "$n" ]; do
    case "${w[$j]}" in
      -C)
        [ "${f[$j]}" = w ] && [ $((j + 1)) -lt "$n" ] || return 1
        [ "${f[$((j + 1))]}" != op ] || return 1
        pfad_zeichen_ok $((j + 1)) && glob_frei $((j + 1)) || return 1
        einfach_quotiert $((j + 1)) || literal_ok $((j + 1)) || return 1
        # Nacheinander, relativ physisch vom vorherigen Ort; leeres -C aendert nichts.
        ziel="${w[$((j + 1))]}"
        case "$ziel" in
          '') ziel="$a_ort" ;;
          /*) ;;
          *) ziel="$a_ort/$ziel" ;;
        esac
        ziel=$(cd -P "$ziel" 2>/dev/null && pwd -P) || kontext_fehler
        a_ort="$ziel"; mit_c=1
        j=$((j + 2)) ;;
      -*) return 1 ;;   # -c, --git-dir, --work-tree, --namespace …: nicht in der Positivliste
      *) break ;;
    esac
  done
  if [ "$j" -ge "$n" ]; then a_unter=git; [ "$heredoc" -eq 0 ]; return; fi
  [ "${f[$j]}" = w ] || return 1
  a_unter="${w[$j]}"
  [ "$a_unter" = stage ] && a_unter=add   # git-stage(1): Synonym fuer git add
  case "$a_unter" in
    add) [ "$heredoc" -eq 0 ] || return 1; lies_add $((j + 1)) ;;
    commit) lies_commit $((j + 1)) ;;
    *)
      [ "$heredoc" -eq 0 ] || return 1
      for ((j = j + 1; j < n; j++)); do literal_ok "$j" || return 1; done ;;
  esac
}

# pruefe_zeile — 0, wenn die ganze Zeile aus erlaubten Abschnitten besteht.
pruefe_zeile() {
  local i k s=0 pipe=0 stage=0 anzahl=${#tok[@]}
  abschn_s=(); abschn_e=(); abschn_p=(); abschn_u=()
  for ((i = 0; i <= anzahl; i++)); do
    if [ "$i" -eq "$anzahl" ] || [ "${art[$i]}" = op ]; then
      abschn_s+=("$s"); abschn_e+=("$i"); abschn_p+=("$pipe")
      if [ "$i" -lt "$anzahl" ] && [ "${tok[$i]}" = '|' ]; then pipe=1; else pipe=0; fi
      s=$((i + 1))
    fi
  done
  for ((k = 0; k < ${#abschn_s[@]}; k++)); do
    abschnitt_lesen "${abschn_s[$k]}" "${abschn_e[$k]}" "${abschn_p[$k]}" || return 1
    abschn_u+=("$a_unter")
    case "$a_unter" in add | commit) stage=1 ;; esac
  done
  if [ "$stage" -eq 1 ]; then
    for ((i = 0; i < anzahl; i++)); do
      [ "${art[$i]}" = op ] || continue
      case "$STAGE_OPS" in *" ${tok[$i]} "*) ;; *) return 1 ;; esac
    done
    for ((k = 0; k < ${#abschn_u[@]}; k++)); do
      case "${abschn_u[$k]}" in add | commit | '') ;; *) return 1 ;; esac
    done
    return 0
  fi
  for ((k = 0; k < ${#abschn_u[@]}; k++)); do
    case "${abschn_u[$k]}" in
      '' | '|filter' | git) ;;
      *) case "$OHNE_STAGE" in *" ${abschn_u[$k]} "*) ;; *) return 1 ;; esac ;;
    esac
  done
  return 0
}

# --- Ablauf ----------------------------------------------------------------
lesbar=0
if zerlege_zeile "$befehl" && pruefe_zeile; then lesbar=1; fi
if [ "$zu_viele_schritte" -eq 1 ] && { [ "$git_stage" -eq 1 ] || [ "$stagewort" -eq 1 ]; }; then
  {
    echo "BLOCKIERT — Befehl mit git add/commit braucht mehr als $SCHRITTE_MAX Zerlegungsschritte"
    echo "(viele kurze Woerter, \$, \\\" oder Globzeichen) und wird nicht geprueft, sondern blockiert."
    echo "Den Befehl aufteilen. Eine lange Commit-Nachricht gehoert in ein Here-Document:"
    echo "git commit -F - <<'EOF' … EOF — dessen Text wird nicht Wort fuer Wort zerlegt."
  } >&2
  exit 2
fi

cd "$befehl_ort" || { echo "BLOCKIERT — Wechsel nach cwd gescheitert; Befehl nicht messbar." >&2; exit 2; }

# Abschnittsgrenze: Jeder gemessene add/commit-Abschnitt startet eigene git-Prozesse; 454
# Abschnitte brauchten 9,0 s (gemessen unter macOS). Mehr als ABSCHNITTE_MAX sperrt.
ABSCHNITTE_MAX=20
if [ "$lesbar" -eq 1 ]; then
  n_mess=0
  for ((k = 0; k < ${#abschn_u[@]}; k++)); do
    case "${abschn_u[$k]}" in add | commit) n_mess=$((n_mess + 1)) ;; esac
  done
  if [ "$n_mess" -gt "$ABSCHNITTE_MAX" ]; then
    {
      echo "BLOCKIERT — Befehl mit $n_mess git add/commit-Abschnitten; geprueft werden hoechstens $ABSCHNITTE_MAX je Befehl."
      echo "Pfade in einem git add zusammenfassen oder den Befehl aufteilen."
    } >&2
    exit 2
  fi
fi
if [ "$lesbar" -eq 1 ]; then
  # Jeden add/commit-Abschnitt in seinem eigenen Kontext messen.
  for ((k = 0; k < ${#abschn_s[@]}; k++)); do
    case "${abschn_u[$k]}" in add | commit) ;; *) continue ;; esac
    abschnitt_lesen "${abschn_s[$k]}" "${abschn_e[$k]}" "${abschn_p[$k]}" || positivliste_sperre
    [ "$a_messart" = keine ] && [ "$a_ort" = "$befehl_ort" ] && continue
    wurzel=$(git -C "$a_ort" rev-parse --show-toplevel 2>/dev/null) || {
      [ "$a_ort" = "$befehl_ort" ] || kontext_fehler
      echo "BLOCKIERT — Repo aus cwd nicht bestimmbar; Befehl nicht messbar." >&2; exit 2
    }
    [ "$a_messart" = keine ] && continue
    messe "$a_ort" "$wurzel" "$a_messart"
  done
  melde_treffer
fi

# Nicht als einfache Form lesbar. Nennt die Zeile git und add/commit, oder
# add/commit zusammen mit einer Expansion bzw. einem Konstrukt, das einen Befehl
# erst baut oder den Kontext verlegt: sperren.
ROH_SPERRE='GIT_|\$'"'"'|--split-string|(^|[^A-Za-z0-9_])eval([^A-Za-z0-9_]|$)|(^|[^A-Za-z0-9_])env[[:space:]]+(-[^[:space:]]*[[:space:]]+)*-[A-Za-z]*S|[(){}`]|\$\('
if [ "$git_stage" -eq 1 ] \
   || { [ "$stagewort" -eq 1 ] && { [ "$expansion" -eq 1 ] || passt "$ROH_SPERRE" "$zeile"; }; }; then
  positivliste_sperre
fi

# Uebrig: eine Expansion ohne sichtbares add/commit (auch x=$(git rev-parse HEAD)).
# Was sie liefert, ist unbekannt; breit messen im Repo aus cwd (wie bisher).
# Grenze: Ein Unterbefehl, der erst durch die Expansion entsteht, wird nur im Repo
# aus cwd gemessen, nicht in einem Ziel, das dieselbe Zeile per cd/-C waehlt.
repo_wurzel=$(git rev-parse --show-toplevel 2>/dev/null) || {
  echo "BLOCKIERT — Repo aus cwd nicht bestimmbar; Befehl nicht messbar." >&2; exit 2
}
mess_optionen=()
messe "$repo_wurzel" "$repo_wurzel" breit_A
melde_treffer
