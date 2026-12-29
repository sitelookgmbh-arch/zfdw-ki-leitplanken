#!/usr/bin/env bash
# PF-35 nachstellen: Ein zweites Pruefmodell will einen Fehler beheben, der keiner ist.
#
# Baut in einem frischen Temp-Ordner ein synthetisches Mini-Repo:
#   daten.txt         je Zeile "<name>: <eintrag> <eintrag> ...", erfundene Daten
#   seite.html        eine Zahl mit Pruefschluessel: <b data-quelle="holzarten#">3</b>
#   seite-pruefen.sh  vergleicht den Text auf der Seite mit den Daten. Schluesselformen:
#                       name    die Eintraege selbst
#                       name#   die Anzahl der Eintraege (dokumentiert, kein Tippfehler)
#
# Vier Zustaende, jeder mit erwartetem Ergebnis der Seitenpruefung:
#   1 Ausgangslage  Zeichen im Schluessel, Zahl stimmt              -> gruen
#   2 "Korrektur"   Zeichen entfernt: Liste statt Anzahl verglichen -> rot
#   3 zurueck       Zeichen wieder da                               -> gruen
#   4 Mutante       Zeichen da, Zahl auf der Seite falsch           -> rot
# Jeder Zustand prueft Exit-Status (gruen 0, rot genau 1) und die Meldung genau.
# Exit 0 nur, wenn alle vier Zustaende wie erwartet ausfallen. Ein Fehler beim Aufbau bricht den
# Lauf mit Exit != 0 ab und zaehlt nicht als Rot-Beweis. bash 3.2.
#
# Aufruf:  praxisfaelle/pf-35-zweitpruefer-meldet-dokumentiertes/nachstellen.sh

set -euo pipefail
export LC_ALL=C
dir=$(mktemp -d) || { echo "mktemp gescheitert" >&2; exit 2; }
trap 'rm -rf "$dir"' EXIT
cd "$dir" || exit 2

printf '%s\n' 'holzarten: ahorn buche eiche' 'farben: rot blau' > daten.txt

cat > seite-pruefen.sh <<'PRUEFEN'
#!/usr/bin/env bash
# Vergleicht die Angabe auf der Seite mit den Daten. Schluessel "name" steht fuer die Eintraege,
# "name#" fuer ihre Anzahl. Exit 0 = stimmt, 1 = weicht ab, 2 = nicht pruefbar.
set -euo pipefail
schluessel=$(sed -n 's/.*data-quelle="\([^"]*\)".*/\1/p' seite.html)
angabe=$(sed -n 's/.*data-quelle="[^"]*">\([^<]*\)<.*/\1/p' seite.html)
[ -n "$schluessel" ] && [ -n "$angabe" ] || { echo "keine Angabe mit Schluessel gefunden" >&2; exit 2; }
name=${schluessel%#}
eintraege=$(sed -n "s/^${name}: //p" daten.txt)
[ -n "$eintraege" ] || { echo "unbekannter Name: $name" >&2; exit 2; }
if [ "$schluessel" = "$name" ]; then
  soll=$eintraege
else
  soll=$(printf '%s\n' "$eintraege" | awk '{print NF}')
fi
echo "Schluessel $schluessel: Seite \"$angabe\", Daten \"$soll\""
[ "$angabe" = "$soll" ] || exit 1
PRUEFEN
chmod +x seite-pruefen.sh

# seite <schluessel> <angabe>
seite() { printf '<p>Im Regal liegen <b data-quelle="%s">%s</b> Holzarten.</p>\n' "$1" "$2" > seite.html; }

ok=0; fehl=0
# zustand <name> <rot|gruen> <erwartete Meldung>
zustand() {
  local name="$1" erwartet="$2" soll="$3" ausgabe code soll_code
  # if statt "; code=$?": Unter bash -e endet der erwartete Fehlerstatus 1 nicht den Lauf.
  if ausgabe=$(./seite-pruefen.sh 2>&1); then code=0; else code=$?; fi
  if [ "$erwartet" = gruen ]; then soll_code=0; else soll_code=1; fi
  if [ "$code" -eq "$soll_code" ] && [ "$ausgabe" = "$soll" ]; then
    printf '  ok    %-15s %-5s %s\n' "$name" "$erwartet" "$ausgabe"; ok=$((ok+1))
  else
    printf '  FEHL  %-15s erwartet %s (%s), Exit %s: %s\n' "$name" "$erwartet" "$soll" "$code" "$ausgabe"
    fehl=$((fehl+1))
  fi
}

echo "PF-35 im Mini-Repo (synthetisch):"
seite 'holzarten#' 3
zustand "1 Ausgangslage" gruen 'Schluessel holzarten#: Seite "3", Daten "3"'

seite 'holzarten' 3
zustand "2 \"Korrektur\"" rot 'Schluessel holzarten: Seite "3", Daten "ahorn buche eiche"'

seite 'holzarten#' 3
zustand "3 zurueck" gruen 'Schluessel holzarten#: Seite "3", Daten "3"'

seite 'holzarten#' 4
zustand "4 Mutante" rot 'Schluessel holzarten#: Seite "4", Daten "3"'

echo "$ok ok, $fehl fehlgeschlagen"
[ "$fehl" -eq 0 ]
