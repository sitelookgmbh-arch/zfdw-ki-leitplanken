#!/usr/bin/env bash
# guard-geschuetzte-daten.sh — PreToolUse-Hook (Bash)
#
# Blockt Versuche, geschuetzte Dateien in die Versionsverwaltung zu bringen.
#
# Prueft die WIRKUNG des Befehls, nicht seinen Wortlaut: bei einem Bulk-Add
# (`git add -A`, `git add .`, `git add -u`, `git commit -am`) taucht der
# Dateiname im Befehl gar nicht auf — genau dort versagt jede textuelle Regel.
# Der Guard misst deshalb mit `git add --dry-run`, was der Befehl tatsaechlich
# stagen wuerde. Gemessen, nicht geschaetzt. Nennt ein schlichter Befehl
# woertliche Pfade (`git add notiz.md`, `git commit -m x datei`), misst er nur
# diese; alles, was er nicht sicher zerlegen kann, misst er breit wie bisher.
#
# Einbindung (.claude/settings.json):
#   "hooks": { "PreToolUse": [ { "matcher": "Bash",
#     "hooks": [ { "type": "command", "command": ".claude/hooks/guard-geschuetzte-daten.sh" } ] } ] }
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
# (Kommentare mit #). Fehlt jede davon, gelten die Vorgaben unten.
#
# Bekannte Ueberdeckung: Der Guard unterscheidet nicht, ob "git add" ein Befehl
# oder Teil eines Zitats ist. Liegt gleichzeitig eine geschuetzte Datei im
# Arbeitsbaum, blockt er auch dann. Bewusst so — ein Fehlalarm kostet eine
# Nachfrage, ein Datenabfluss kostet mehr. Wer das anders gewichtet, verschaerft
# das Muster in der Zeile unten.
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
  'shared/data/*'
  'seed/real/*'
)

modus=hook
[ "${1:-}" = "--staged" ] && modus=staged

# Im Hook-Modus kommt der Werkzeugaufruf als JSON ueber stdin. Im Modus
# --staged (git pre-commit) gibt es keinen Befehl zu lesen, nur den Index.
if [ "$modus" = hook ]; then
  eingabe=$(cat)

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

  befehl=$(printf '%s' "$eingabe" | jq -r '.tool_input.command // empty' 2>/dev/null)
  [ -z "$befehl" ] && befehl="$eingabe"
  # Wo der Befehl laeuft: Claude Code und Codex liefern das Feld cwd. Relative
  # Pfade im Befehl gelten dort, nicht zwingend im Arbeitsverzeichnis des Hooks.
  befehl_ort=$(printf '%s' "$eingabe" | jq -r '.cwd // empty' 2>/dev/null)
  mess_ort="$befehl_ort"

  # Nur Befehle interessieren, die etwas in die Versionsverwaltung bringen
  # koennen: git add in jeder Form — und git commit, das mit -a oder mit
  # Pfadangaben selbst stagt. GIT_VOR deckt globale Optionen vor dem
  # Unterbefehl ab, auch solche mit Wert (`git -C <pfad> add`, `git -c k=v add`).
  # Lieber eine Option zu viel als Wert lesen als einen git-Aufruf uebersehen.
  # GIT_PROG: git auch mit Pfadpraefix (/usr/bin/git, ./git, ../bin/git) und in
  # Anfuehrungszeichen ("/usr/bin/git", './git'); die Zerlegung liest sie dann.
  GIT_PROG='([^[:space:];&|]*/)?["'"'"']?git["'"'"']?'
  # Git auch direkt nach Klammer, Block, Negation oder Backtick ("(git add", "{ git add").
  GIT_VOR='(^|[;&|(){}!`]|\s)'"$GIT_PROG"'\s+(-\S*(\s+("[^"]*"|'"'"'[^'"'"']*'"'"'|[^-[:space:];&|]\S*))?\s+)*'
  # Zeilenfortsetzungen (Backslash + Zeilenende) verbinden die Shell-Woerter; vor jeder
  # Erkennung entfernen. Die entquotete Kopie (ohne " ' \) erkennt zusammengesetzte
  # Schreibweisen wie g"i"t oder "GIT_DI""R=…" (fail-closed, nur fuer Erkennung).
  befehl_zeile="${befehl//\\$'\n'/}"
  befehl_entq=$(printf '%s' "$befehl_zeile" | tr -d "\"'\\\\")
  # Expansionen werden nie ausgefuehrt. Sie koennen auch den Unterbefehl
  # liefern; deshalb unabhaengig vom woertlichen git-Muster breit messen.
  # Ein $ oder Backtick in einfachen Anfuehrungszeichen ist woertlich und zaehlt nicht.
  substitution=0
  ohne_einfache=$(printf '%s' "$befehl_zeile" | sed "s/'[^']*'//g")
  case "$ohne_einfache" in *['$`']*) substitution=1 ;; esac
  [ "$substitution" -eq 1 ] \
    || printf '%s' "$befehl_zeile" | grep -qE "${GIT_VOR}add(\s|$)" \
    || printf '%s' "$befehl_zeile" | grep -qE "${GIT_VOR}commit(\s|$)" \
    || printf '%s' "$befehl_entq" | grep -qE "${GIT_VOR}add(\s|$)" \
    || printf '%s' "$befehl_entq" | grep -qE "${GIT_VOR}commit(\s|$)" \
    || exit 0
  case "$mess_ort" in
    /*) [ -d "$mess_ort" ] || { echo "BLOCKIERT — cwd ist kein vorhandenes Verzeichnis." >&2; exit 2; } ;;
    *) echo "BLOCKIERT — cwd fehlt oder ist ungueltig." >&2; exit 2 ;;
  esac
fi

# zerlege BEFEHL — zerlegt einen EINFACHEN Befehl in Woerter (Array tok).
# Rueckgabe 1, sobald etwas nicht sicher zu lesen ist: Kette, Pipe, Umleitung,
# Subshell, $Variable, $(…), Backticks, Backslash, Glob, Klammern, Tilde,
# Kommentar, Zeilenumbruch ausserhalb von Anfuehrungszeichen. Bewusst eine
# Positivliste: Was hier nicht ausdruecklich erlaubt ist, gilt als unlesbar —
# Unlesbare Kontextwechsel blockieren; andere Formen werden breit gemessen.
zerlege() {
  local rest="$1" teil lauf wort="" begonnen=0
  tok=()
  # Stueckweise statt zeichenweise: bash 3.2 (macOS) braucht fuer ${s:i:1}
  # lineare Zeit je Zugriff — bei langen Commit-Nachrichten waeren das Sekunden.
  while [ -n "$rest" ]; do
    case "$rest" in
      [' '$'\t']*)
        if [ "$begonnen" -eq 1 ]; then tok+=("$wort"); wort=""; begonnen=0; fi
        rest="${rest:1}" ;;
      "'"*)
        teil="${rest:1}"
        case "$teil" in *"'"*) ;; *) return 1 ;; esac
        wort+="${teil%%\'*}"; begonnen=1; rest="${teil#*\'}" ;;
      '"'*)
        teil="${rest:1}"
        case "$teil" in *'"'*) ;; *) return 1 ;; esac
        lauf="${teil%%\"*}"
        case "$lauf" in *['$`\']*) return 1 ;; esac
        wort+="$lauf"; begonnen=1; rest="${teil#*\"}" ;;
      [A-Za-z0-9._/@+,=:%-]*)
        lauf="${rest%%[!A-Za-z0-9._/@+,=:%-]*}"
        wort+="$lauf"; begonnen=1; rest="${rest#"$lauf"}" ;;
      *) return 1 ;;
    esac
  done
  [ "$begonnen" -eq 1 ] && tok+=("$wort")
  return 0
}

# Eine Pfadangabe, die gezielt gemessen werden darf: woertlich, ohne
# git-Pathspec-Magie (:/, :(glob)…), ohne Platzhalter, nicht "." und nicht leer.
# Alles andere misst der Guard breit.
# Ausnahme: Nach einem gelesenen `git -C <pfad>` gilt "." als messbar. Dann
# misst der Guard ohnehin im Zielverzeichnis, und "." ist genau dieses.
gezielt_messbar() {
  case "$1" in
    .) [ "$mit_c" -eq 1 ] && return 0; return 1 ;;
    '' | :* | *[*?[]*) return 1 ;;
  esac
  return 0
}

# messart: alt | breit_A | breit_u | gezielt | keine
#   alt     — Befehl nicht sicher zerlegbar: Regeln wie vor der gezielten Messung
#   gezielt — `git add|commit … -- <pfade>`: nur diese Pfade messen
messart=alt
mess_optionen=()
pfade=()
mit_c=0   # 1, wenn mindestens ein woertliches -C gelesen wurde

pruefe_add() { # wertet tok[2..] eines `git add` aus
  local a nach_dd=0 zwang=0 nur_verfolgt=0 breit=0
  for a in "${tok[@]:2}"; do
    if [ "$nach_dd" -eq 0 ]; then
      case "$a" in
        --) nach_dd=1; continue ;;
        -f | --force) zwang=1; continue ;;
        -u | --update) nur_verfolgt=1; continue ;;
        -v | --verbose) continue ;;
        -*) messart=alt; return ;;   # -A, --all, -p, -N, --pathspec-from-file …
      esac
    fi
    gezielt_messbar "$a" || breit=1
    pfade+=("$a")
  done
  if [ "${#pfade[@]}" -eq 0 ] || [ "$breit" -eq 1 ]; then
    if [ "$nur_verfolgt" -eq 1 ]; then messart=breit_u; else messart=breit_A; fi
    return
  fi
  [ "$zwang" -eq 1 ] && mess_optionen+=(-f)
  [ "$nur_verfolgt" -eq 1 ] && mess_optionen+=(-u)
  messart=gezielt
}

pruefe_commit() { # wertet tok[2..] eines `git commit` aus
  local a b j nach_dd=0 wert_folgt=0 alle=0 breit=0
  for a in "${tok[@]:2}"; do
    if [ "$wert_folgt" -eq 1 ]; then wert_folgt=0; continue; fi
    if [ "$nach_dd" -eq 1 ]; then
      gezielt_messbar "$a" || breit=1; pfade+=("$a"); continue
    fi
    case "$a" in
      --) nach_dd=1 ;;
      --all) alle=1 ;;
      --pathspec-from-file | --pathspec-from-file=*) breit=1 ;;
      # Optionen mit Wert im naechsten Wort. Eine hier fehlende Option wird als
      # Pfad gelesen und gemessen — die sichere Richtung.
      --message | --file | --reuse-message | --reedit-message | --fixup | --squash | \
      --author | --date | --template | --cleanup | --trailer) wert_folgt=1 ;;
      --*) ;;
      -?*)
        b="${a#-}"
        for ((j = 0; j < ${#b}; j++)); do
          case "${b:j:1}" in
            a) alle=1 ;;
            m | F | C | c | t) [ $((j + 1)) -lt ${#b} ] || wert_folgt=1; break ;;
            S | u) break ;;   # optionaler Wert, nur angehaengt
          esac
        done ;;
      *) gezielt_messbar "$a" || breit=1; pfade+=("$a") ;;
    esac
  done
  # commit stagt nur bereits Verfolgtes: mit -a alles, mit Pfaden diese Pfade.
  if [ "$alle" -eq 1 ] || [ "$breit" -eq 1 ]; then messart=breit_u
  elif [ "${#pfade[@]}" -gt 0 ]; then mess_optionen+=(-u); messart=gezielt
  else messart=keine
  fi
}

kontext_fehler() {
  echo "BLOCKIERT — Git-Zielkontext nicht sicher aufloesbar." >&2
  exit 2
}

# normalisiere_git — macht aus tok einen Aufruf mit tok[0]=git, wenn der
# Programmname git ist: auch mit Pfadpraefix (/usr/bin/git, ./git) und nach
# vorangestelltem command, exec, env oder VAR=wert. Optionen dieser Vorsaetze
# (env -i, command -p) liest er nicht; dann bleibt tok unveraendert, und der
# Befehl laeuft wie bisher ueber die breite Messung bzw. die Sperre.
# GIT_*-Zuweisungen sind hier schon gesperrt (siehe Pruefung davor).
normalisiere_git() {
  local vorsatz=1
  while [ "${#tok[@]}" -gt 0 ] && [ "$vorsatz" -eq 1 ]; do
    case "${tok[0]}" in
      command | exec | [A-Za-z_]*=*) tok=("${tok[@]:1}") ;;
      env)
        tok=("${tok[@]:1}")
        while [ "${#tok[@]}" -gt 0 ]; do
          case "${tok[0]}" in
            [A-Za-z_]*=*) tok=("${tok[@]:1}") ;;
            *) break ;;
          esac
        done ;;
      *) vorsatz=0 ;;
    esac
  done
  case "${tok[0]:-}" in
    git | */git) tok[0]=git; return 0 ;;
  esac
  return 1
}

if [ "$modus" = hook ]; then
  # GIT_DIR, GIT_WORK_TREE & Co. verlegen den Zielkontext, ob als Zuweisung vor
  # git (mit oder ohne env/command, quotiert oder nicht) oder als Zuweisung bzw.
  # Export irgendwo in derselben Zeile. Nicht aufloesen, sondern sperren
  # (fail-closed). Grenze: Was frueher in der Sitzung exportiert wurde, sieht der
  # Guard nicht. Erfasst wird jede GIT_*-Variable, nicht nur eine feste Liste.
  einfach=0
  if [ "$substitution" -eq 0 ] && [ "$befehl_zeile" = "$befehl" ] && zerlege "$befehl"; then einfach=1; fi
  if [ "$einfach" -eq 1 ]; then
    # Einfacher Befehl: Woerter vor dem LETZTEN Wort, das ein Git-Programm ist, gelten
    # als Vorsaetze; dort sperrt jede GIT_*-Zuweisung. So zaehlt ein Optionswert namens
    # git (env -u git, sudo -u git) nicht als Ende. Eine Commit-Nachricht ist ein Wort
    # und kein Git-Programm. env -S/--split-string baut eine neue Zeile: sperren.
    letztes=-1; i=0
    for wort in "${tok[@]}"; do
      case "$wort" in git | */git) letztes=$i ;; esac
      i=$((i + 1))
    done
    i=0
    for wort in "${tok[@]}"; do
      [ "$i" -lt "$letztes" ] || break
      case "$wort" in
        GIT_[A-Za-z0-9_]*=*) kontext_fehler ;;
      esac
      i=$((i + 1))
    done
    if [ "${tok[0]:-}" = env ]; then
      for wort in "${tok[@]:1}"; do
        case "$wort" in
          -S* | --split-string*) kontext_fehler ;;
          -*) ;;
          *) break ;;
        esac
      done
    fi
  else
    # Kette, Substitution oder unlesbar: jede GIT_*-Zuweisung und jeder Export
    # eines GIT_*-Namens in der Zeile sperrt. Fehlalarm bei solchen Texten in
    # einer Commit-Nachricht innerhalb einer Kette wird in Kauf genommen.
    GIT_ENV_ZEILE='(^|[[:space:];&|(`"'"'"'])GIT_[A-Za-z0-9_]*\+?='
    GIT_ENV_EXPORT='(^|[;&|(]|[[:space:]])(export|declare|typeset|local|readonly)([[:space:]]+[^;&|]*)?[[:space:]]GIT_[A-Za-z0-9_]*'
    # Pruefung auf der Zeile ohne Fortsetzungen und auf der entquoteten Kopie (B1).
    for zeile in "$befehl_zeile" "$befehl_entq"; do
      if printf '%s' "$zeile" | grep -qE -- "$GIT_ENV_ZEILE" ||
          printf '%s' "$zeile" | grep -qE -- "$GIT_ENV_EXPORT"; then
        kontext_fehler
      fi
    done
  fi
  if [ "$einfach" -eq 1 ] && normalisiere_git; then
    # Kontextoptionen in Reihenfolge lesen; niemals die Eingabe ausfuehren.
    kontext=()
    hat_kontext=0
    wert_folgt=0
    for wort in "${tok[@]:1}"; do
      if [ "$wert_folgt" -eq 1 ]; then wert_folgt=0; continue; fi
      case "$wort" in
        -C|--git-dir|--git-dir=*|--work-tree|--work-tree=*) hat_kontext=1; break ;;
        -c|--config-env|--namespace|--super-prefix) wert_folgt=1 ;;
        -*) ;;
        *) break ;; # Erst ein Wort ausserhalb eines Optionswerts ist der Unterbefehl.
      esac
    done
    if [ "$hat_kontext" -eq 1 ]; then
      while [ "${tok[1]:-}" != add ] && [ "${tok[1]:-}" != commit ]; do
        case "${tok[1]:-}" in
          -C)
            [ "${#tok[@]}" -ge 3 ] || kontext_fehler
            case "${tok[2]}" in
              '') ziel="$befehl_ort" ;;
              /*) ziel="${tok[2]}" ;;
              *) ziel="$befehl_ort/${tok[2]}" ;;
            esac
            ziel=$(cd -P "$ziel" 2>/dev/null && pwd -P) || kontext_fehler
            befehl_ort="$ziel"; mit_c=1
            tok=(git "${tok[@]:3}") ;;
          --git-dir | --work-tree)
            [ "${#tok[@]}" -ge 3 ] && [ -n "${tok[2]}" ] || kontext_fehler
            kontext+=("${tok[1]}=${tok[2]}")
            tok=(git "${tok[@]:3}") ;;
          --git-dir=* | --work-tree=*)
            kontext+=("${tok[1]}"); tok=(git "${tok[@]:2}") ;;
          -* | '') kontext_fehler ;;
          *) break ;; # Anderer Unterbefehl: breit im aufgeloesten Kontext messen.
        esac
      done
      mess_ort="$befehl_ort"
      # Git loest relative --git-dir/--work-tree nach allen -C auf. Danach
      # absolute Werte festhalten, damit auch Messungen im Stamm gleich bleiben.
      if [ "${#kontext[@]}" -gt 0 ]; then
        ziel_git=$(git -C "$mess_ort" "${kontext[@]}" rev-parse --absolute-git-dir 2>/dev/null) || kontext_fehler
        ziel_baum=$(git -C "$mess_ort" "${kontext[@]}" rev-parse --show-toplevel 2>/dev/null) || kontext_fehler
        export GIT_DIR="$ziel_git" GIT_WORK_TREE="$ziel_baum"
      fi
    fi
    case "${tok[1]:-}" in
      add) pruefe_add ;;
      commit) pruefe_commit ;;
    esac
  else
    # Nur unlesbare Git-Kontextoptionen sperren; Shell-Verhalten bleibt gleich.
    # Optionen anderer Programme und Argumente nach dem Unterbefehl zaehlen
    # nicht. Nur globale Optionen mit bekanntem Pflichtwert verbrauchen ein Wort.
    GIT_KONTEXT_VOR='(^|[;&|]|\s)'"$GIT_PROG"'\s+(((-c|--config-env|--namespace|--super-prefix)\s+("[^"]*"|'"'"'[^'"'"']*'"'"'|[^[:space:];&|]+)|-[^[:space:];&|]*)\s+)*'
    if printf '%s' "$befehl" | grep -qE -- "${GIT_KONTEXT_VOR}(-C|--git-dir|--work-tree)([=[:space:]]|$)"; then
      kontext_fehler
    fi
  fi
  # Nicht zerlegbar oder kein schlichtes `git add|commit`: messart bleibt alt.
  [ "$messart" = keine ] && [ "${hat_kontext:-0}" -eq 0 ] && exit 0
fi

if [ "$modus" = hook ]; then
  cd "$mess_ort" || { echo "BLOCKIERT — Wechsel nach cwd gescheitert; Befehl nicht messbar." >&2; exit 2; }
fi
repo_wurzel=$(git rev-parse --show-toplevel 2>/dev/null) || {
  [ "$modus" = hook ] && { echo "BLOCKIERT — Repo aus cwd nicht bestimmbar; Befehl nicht messbar." >&2; exit 2; }
  exit 0
}
cd "$repo_wurzel" || { [ "${hat_kontext:-0}" -eq 1 ] && kontext_fehler; exit 0; }
[ "$messart" = keine ] && exit 0

musterdatei=".claude/geschuetzte-pfade"
for kandidat in .claude/geschuetzte-pfade .codex/geschuetzte-pfade .geschuetzte-pfade; do
  if [ -f "$kandidat" ]; then musterdatei="$kandidat"; break; fi
done
muster=()
if [ -f "$musterdatei" ]; then
  while IFS= read -r zeile; do
    zeile="${zeile%%#*}"
    zeile="$(printf '%s' "$zeile" | tr -d '[:space:]')"
    [ -n "$zeile" ] && muster+=("$zeile")
  done < "$musterdatei"
fi
[ ${#muster[@]} -eq 0 ] && muster=("${VORGABE_MUSTER[@]}")

# Kandidaten: was der Befehl TATSAECHLICH stagen wuerde — gemessen mit
# `git add --dry-run`, nicht geschaetzt mit `git status`. Der Unterschied ist
# nicht kosmetisch: `git status` weiss nichts darueber, ob eine Datei vom
# Befehl ueberhaupt erfasst wuerde, und beruecksichtigt .gitignore nicht.
#
#   -u / --update / commit -a  -> nur bereits Verfolgtes
#   alles andere               -> auch Unverfolgtes
#
# Ohne diese Unterscheidung kommt ein Fehlalarm garantiert: `git add -u` bei
# gleichzeitig herumliegender, unverfolgter .env. Und ein Guard, der grundlos
# blockt, wird abgeschaltet — danach schuetzt er gar nichts mehr.
if [ "$modus" = staged ]; then
  # Was schon im Index liegt — hinzugefuegt oder geaendert.
  kandidaten=$(git diff --cached --name-only --diff-filter=ACMR 2>/dev/null)
else
  if [ "$messart" = alt ]; then
    # Wie vor der gezielten Messung: -u bzw. commit -a misst Verfolgtes, jedes
    # andere git add alles, ein unlesbares git commit (Pfade moeglich) Verfolgtes.
    if [ "$substitution" -eq 1 ]; then
      messart=breit_A
    elif printf '%s' "$befehl" | grep -qE "${GIT_VOR}add\s+(-u|--update)(\s|$)" \
       || printf '%s' "$befehl" | grep -qE "${GIT_VOR}commit([^;&|]*)?\s-[A-Za-z]*a"; then
      messart=breit_u
    elif printf '%s' "$befehl" | grep -qE "${GIT_VOR}add(\s|$)"; then
      messart=breit_A
    else
      messart=breit_u
    fi
  fi

  if [ "$messart" = gezielt ] \
     && [ "$(git -C "$befehl_ort" rev-parse --show-toplevel 2>/dev/null)" != "$repo_wurzel" ]; then
    # Ohne Kontextoption bleibt die bisherige breite Messung erhalten.
    if [ "${hat_kontext:-0}" -eq 1 ]; then kontext_fehler; fi
    messart=breit_A
  fi

  if [ "$messart" = gezielt ]; then
    # Nur die Pfade des Befehls, gemessen dort, wo der Befehl laeuft. Ausgabe
    # ist relativ zur Repo-Wurzel. Fehlt ein Pfad, scheitert der Trockenlauf
    # (rc != 0) — dann greift unten der Rueckfall auf den ganzen Arbeitsbaum.
    roh=$(git -C "$befehl_ort" add --dry-run ${mess_optionen[@]+"${mess_optionen[@]}"} -- "${pfade[@]}" 2>/dev/null); rc=$?
  elif [ "$messart" = breit_u ]; then
    roh=$(git add -u --dry-run 2>/dev/null); rc=$?
  else
    roh=$(git add -A --dry-run 2>/dev/null); rc=$?
  fi

  if [ "$rc" -ne 0 ]; then
    # Rueckfall nur bei echtem Fehlschlag (alter git, Sonderzustand, Pfad
    # existiert nicht). Ein LEERES Messergebnis ist kein Fehlschlag, sondern
    # die Aussage "nichts betroffen".
    kandidaten=$(git status --porcelain --untracked-files=all 2>/dev/null | sed 's/^...//' | sed 's/.* -> //')
  else
    # Zeilenformat: add 'pfad' / remove 'pfad'. Nur Hinzufuegen interessiert.
    kandidaten=$(printf '%s\n' "$roh" | sed -n "s/^add '\(.*\)'$/\1/p")
  fi
fi
[ -z "$kandidaten" ] && exit 0

treffer=()
while IFS= read -r pfad; do
  [ -z "$pfad" ] && continue
  pfad="${pfad%\"}"; pfad="${pfad#\"}"
  basis="${pfad##*/}"
  for m in "${muster[@]}"; do
    # shellcheck disable=SC2053
    if [[ "$pfad" == $m || "$basis" == $m ]]; then
      treffer+=("$pfad")
      break
    fi
  done
done <<< "$kandidaten"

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
