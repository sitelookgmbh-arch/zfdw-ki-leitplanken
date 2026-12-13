#!/usr/bin/env bash
# gegenfaelle.sh — spielt historische Umgehungen aus U1 gegen den Guard an mehreren Staenden.
#
# Je Fall: der Guard in der Fassung des geprueften Heads (Soll: Exit 0, die Umgehung bestand)
# und in spaeteren Fassungen (Soll: Exit 2, geschlossen). Dazu fuehrt das Skript den Befehl
# in einer isolierten Vorrichtung echt aus und prueft, ob Git die geschuetzte Datei wirklich
# stagt. Erst beides zusammen heisst "Umgehung reproduziert".
#
# Aufruf (aus der Wurzel des Repos):
#   untersuchungen/u1-guard-haertung/messung/gegenfaelle.sh [FAELLE.tsv]
# Ausgabe: eine Zeile je Fall und Stand, am Ende "Gegenfaelle: N geprueft, M abweichend".
# Exit 0 nur, wenn jeder Stand sein Soll trifft.
#
# Die Faelle stehen in gegenfaelle.tsv: id, befehl, stand:soll[,stand:soll ...].
# Der Befehl laeuft im Startrepo; ../ziel ist ein zweites Repo mit .env als geschuetzter Datei.
# Der Guard fuehrt nichts aus; er bekommt die Zeile als PreToolUse-Eingabe.
set -uo pipefail
hier="$(cd "$(dirname "$0")" && pwd)"
repo="$(git -C "$hier" rev-parse --show-toplevel)"
faelle="${1:-$hier/gegenfaelle.tsv}"
command -v jq >/dev/null || { echo "Abbruch: jq fehlt" >&2; exit 2; }

platz=$(mktemp -d)
trap 'rm -rf "$platz"' EXIT
leer_vorlage="$platz/vorlage"; mkdir -p "$leer_vorlage"
export GIT_TEMPLATE_DIR="$leer_vorlage"   # keine globalen Hook-Vorlagen in die Vorrichtung

vorrichtung() { # baut start/ und ziel/ frisch unter $1
  local p="$1"
  rm -rf "$p"; mkdir -p "$p/start" "$p/ziel"
  git init -q "$p/start"; git init -q "$p/ziel"
  printf 'start.dat\n' > "$p/start/.geschuetzte-pfade"
  mkdir -p "$p/start/.git/info"
  printf '.geschuetzte-pfade\n' > "$p/start/.git/info/exclude"
  printf '.env\n' > "$p/ziel/.geschuetzte-pfade"
  git -C "$p/ziel" -c user.name=u1 -c user.email=u1@example.invalid commit -q --allow-empty -m basis
  touch "$p/ziel/.env"
}

geprueft=0; abweichend=0
printf '# Gegenfaelle U1 · %s · %s · %s · jq %s\n' "$(git --version)" "bash ${BASH_VERSION}" "$(uname -s)" "$(jq --version)"
while IFS=$'\t' read -r id befehl staende; do
  case "$id" in ''|'#'*|id) continue ;; esac
  # 1) echte Ausfuehrung: stagt Git die Datei?
  vorrichtung "$platz/echt"
  ( cd "$platz/echt/start" && eval "$befehl" ) >/dev/null 2>&1
  if git -C "$platz/echt/ziel" ls-files --stage -- .env | /usr/bin/grep -q .; then echt=gestagt; else echt=nicht_gestagt; fi
  # 2) Guard je Stand
  for paar in ${staende//,/ }; do
    stand="${paar%%:*}"; soll="${paar##*:}"
    vorrichtung "$platz/g"
    guard="$platz/guard-$stand.sh"
    git -C "$repo" show "$stand:hooks/guard-geschuetzte-daten.sh" > "$guard" 2>/dev/null || {
      echo "FEHL $id @$stand: Stand nicht lesbar"; abweichend=$((abweichend+1)); continue; }
    chmod +x "$guard"
    jq -n --arg cwd "$platz/g/start" --arg command "$befehl" '{cwd:$cwd,tool_input:{command:$command}}' |
      "$guard" >/dev/null 2>&1
    ist=$?
    geprueft=$((geprueft+1))
    if [ "$ist" = "$soll" ]; then urteil=ok; else urteil=ABWEICHUNG; abweichend=$((abweichend+1)); fi
    printf '%s\t%s\t@%s\tExit %s\tSoll %s\tgit: %s\n' "$urteil" "$id" "$stand" "$ist" "$soll" "$echt"
  done
done < "$faelle"
printf 'Gegenfaelle: %d geprueft, %d abweichend\n' "$geprueft" "$abweichend"
[ "$abweichend" -eq 0 ]
