#!/usr/bin/env bash
# gegenfaelle.sh — spielt historische Umgehungen aus U1 gegen den Guard an mehreren Staenden.
#
# Je Fall: der Guard in der Fassung des geprueften Heads (Soll: Exit 0, die Umgehung bestand)
# und in spaeteren Fassungen (Soll: Exit 2, geschlossen). Dazu fuehrt das Skript den Befehl
# in einer isolierten Vorrichtung echt aus und prueft, ob Git die geschuetzte Datei wirklich
# stagt. Erst beides zusammen heisst "Umgehung reproduziert": Ein Stand zaehlt nur als ok,
# wenn der Guard sein Soll trifft UND die echte Ausfuehrung wirkt (Befehl Exit 0,
# Indexabfrage Exit 0, .env im Index). Das gilt fuer jeden Fall, auch die Kontrolle: Sie
# zeigt, dass die Vorrichtung traegt, also muss auch ihr Befehl echt stagen.
#
# Aufruf (aus der Wurzel des Repos):
#   untersuchungen/u1-guard-haertung/messung/gegenfaelle.sh [FAELLE.tsv] [--mindestens N]
# Ausgabe: eine Zeile je Fall und Stand, am Ende "Gegenfaelle: N geprueft, M abweichend".
# Exit 0 nur, wenn jeder Stand sein Soll trifft und mindestens N Faelle (Standard 3) geprueft
# wurden. Fehlende oder leere Falldatei: Exit 1. Werkzeug- oder Vorrichtungsfehler: Exit 2.
#
# Die Faelle stehen in gegenfaelle.tsv: id, befehl, stand:soll[,stand:soll ...].
# Der Befehl laeuft im Startrepo; ../ziel ist ein zweites Repo mit .env als geschuetzter Datei.
# Der Guard fuehrt nichts aus; er bekommt die Zeile als PreToolUse-Eingabe.
#
# Isolation: Vor jedem Git-Aufruf sind alle geerbten GIT_*-Variablen geleert (sonst schriebe
# z. B. ein GIT_INDEX_FILE ausserhalb der Vorrichtung). Globale und System-Konfiguration sind
# abgeschaltet, Hooks zeigen auf ein leeres Verzeichnis der Vorrichtung. Geloescht wird nur
# unterhalb des eigenen, geprueften Temp-Verzeichnisses.
set -uo pipefail

abbruch() { echo "Abbruch: $1" >&2; exit 2; }

# Geerbte Git-Umgebung leeren, bevor irgendein Git-Prozess startet.
for v in $(compgen -e); do
  case "$v" in GIT_*) unset "$v" ;; esac
done
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null

hier="$(cd "$(dirname "$0")" && pwd)" || abbruch "Skriptverzeichnis nicht bestimmbar"
repo="$(git -C "$hier" rev-parse --show-toplevel)" || abbruch "Repo-Wurzel nicht bestimmbar"
faelle="$hier/gegenfaelle.tsv"; mindestens=3
while [ "$#" -gt 0 ]; do
  case "$1" in
    --mindestens) [ "$#" -ge 2 ] || abbruch "--mindestens braucht eine Zahl"
                  case "$2" in ''|*[!0-9]*) abbruch "--mindestens braucht eine Zahl" ;; esac
                  mindestens="$2"; shift 2 ;;
    *) faelle="$1"; shift ;;
  esac
done
command -v jq >/dev/null || abbruch "jq fehlt"
if [ ! -f "$faelle" ] || [ ! -r "$faelle" ]; then
  echo "Falldatei fehlt oder ist nicht lesbar: $faelle"; echo "Gegenfaelle: 0 geprueft, 0 abweichend"; exit 1
fi

# Temp-Verzeichnis: ohne gueltiges, eigenes Verzeichnis kein rm und kein Git.
platz="$(mktemp -d)" || abbruch "mktemp -d gescheitert"
case "$platz" in /?*) ;; *) abbruch "mktemp -d lieferte keinen absoluten Pfad" ;; esac
[ -d "$platz" ] && [ ! -L "$platz" ] && [ -O "$platz" ] || abbruch "Temp-Verzeichnis ungueltig: $platz"
trap 'rm -rf -- "$platz"' EXIT

loesche() { # loescht nur einen Pfad echt unterhalb von $platz
  case "$1" in "$platz"/?*) ;; *) abbruch "Loeschen ausserhalb der Vorrichtung verweigert: $1" ;; esac
  case "$1" in *..*) abbruch "Loeschen mit .. verweigert: $1" ;; esac
  rm -rf -- "$1"
}

leer_vorlage="$platz/vorlage"; keine_hooks="$platz/keine-hooks"
mkdir -p "$leer_vorlage" "$keine_hooks" || abbruch "Vorrichtung nicht anlegbar"
export GIT_TEMPLATE_DIR="$leer_vorlage"   # keine Hook-Vorlagen in die Vorrichtung

vorrichtung() { # baut start/ und ziel/ frisch unter $1
  local p="$1"
  loesche "$p"
  mkdir -p "$p/start" "$p/ziel" || return 1
  git init -q "$p/start" && git init -q "$p/ziel" || return 1
  git -C "$p/start" config core.hooksPath "$keine_hooks" || return 1
  git -C "$p/ziel" config core.hooksPath "$keine_hooks" || return 1
  printf 'start.dat\n' > "$p/start/.geschuetzte-pfade"
  mkdir -p "$p/start/.git/info"
  printf '.geschuetzte-pfade\n' > "$p/start/.git/info/exclude"
  printf '.env\n' > "$p/ziel/.geschuetzte-pfade"
  git -C "$p/ziel" -c core.hooksPath="$keine_hooks" -c user.name=u1 -c user.email=u1@example.invalid \
    commit -q --allow-empty -m basis || return 1
  touch "$p/ziel/.env"
}

geprueft=0; abweichend=0; faelle_n=0
printf '# Gegenfaelle U1 · %s · %s · %s · jq %s\n' "$(git --version)" "bash ${BASH_VERSION}" "$(uname -s)" "$(jq --version)"
while IFS=$'\t' read -r id befehl staende || [ -n "${id:-}" ]; do
  case "$id" in ''|'#'*|id) continue ;; esac
  faelle_n=$((faelle_n+1))
  # 1) echte Ausfuehrung: stagt Git die Datei?
  vorrichtung "$platz/echt" || abbruch "Vorrichtung fuer $id nicht anlegbar"
  ( cd "$platz/echt/start" && eval "$befehl" ) >/dev/null 2>&1
  befehl_rc=$?
  index="$(git -C "$platz/echt/ziel" ls-files --stage -- .env 2>/dev/null)"
  index_rc=$?
  if [ "$index_rc" -ne 0 ]; then echt="abfrage_fehlgeschlagen"
  elif [ -n "$index" ]; then echt=gestagt
  else echt=nicht_gestagt; fi
  # Wirkung belegt nur: Befehl erfolgreich, Abfrage erfolgreich, Datei im Index.
  echt_ok=1
  { [ "$echt" = gestagt ] && [ "$befehl_rc" -eq 0 ]; } || echt_ok=0
  echt_text="$echt"
  [ "$echt_ok" -eq 1 ] || echt_text="$echt (Befehl Exit $befehl_rc, Abfrage Exit $index_rc)"
  # 2) Guard je Stand
  stand_n=0
  for paar in ${staende//,/ }; do
    stand="${paar%%:*}"; soll="${paar##*:}"
    stand_n=$((stand_n+1))
    vorrichtung "$platz/g" || abbruch "Vorrichtung fuer $id @$stand nicht anlegbar"
    guard="$platz/guard-$stand.sh"
    git -C "$repo" show "$stand:hooks/guard-geschuetzte-daten.sh" > "$guard" 2>/dev/null || {
      echo "FEHL $id @$stand: Stand nicht lesbar"; abweichend=$((abweichend+1)); continue; }
    chmod +x "$guard"
    jq -n --arg cwd "$platz/g/start" --arg command "$befehl" '{cwd:$cwd,tool_input:{command:$command}}' |
      "$guard" >/dev/null 2>&1
    ist=$?
    geprueft=$((geprueft+1))
    if [ "$ist" = "$soll" ] && [ "$echt_ok" -eq 1 ]; then urteil=ok; else urteil=ABWEICHUNG; abweichend=$((abweichend+1)); fi
    printf '%s\t%s\t@%s\tExit %s\tSoll %s\tgit: %s\n' "$urteil" "$id" "$stand" "$ist" "$soll" "$echt_text"
  done
  if [ "$stand_n" -eq 0 ]; then echo "FEHL $id: kein Stand angegeben"; abweichend=$((abweichend+1)); fi
done < "$faelle"
if [ "$faelle_n" -lt "$mindestens" ]; then
  echo "FEHL: nur $faelle_n Faelle in $(basename "$faelle"), verlangt mindestens $mindestens"
  abweichend=$((abweichend+1))
fi
printf 'Gegenfaelle: %d geprueft, %d abweichend\n' "$geprueft" "$abweichend"
[ "$abweichend" -eq 0 ]
