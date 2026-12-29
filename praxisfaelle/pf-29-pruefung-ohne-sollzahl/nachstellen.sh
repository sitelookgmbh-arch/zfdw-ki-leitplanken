#!/usr/bin/env bash
# PF-29 nachstellen: Eine Pruefung, die nur Treffer zaehlt, meldet bei leerer Eingabe "in Ordnung".
#
# Baut in einem frischen Temp-Ordner ein synthetisches Mini-Repo:
#   quelle.txt            je Zeile "<fall>|<text>", drei erfundene Faelle
#   bauen.sh              schreibt je Fall ein Paket nach pakete/<fall>.txt
#                         "ungeteilt": die Fallliste bleibt ein einziger Eintrag (der Fehler)
#                         "geteilt":   die Fallliste wird in Eintraege aufgeteilt
#   pruefung-treffer.sh   sucht nur verbotene Inhalte; kein Treffer = in Ordnung
#   pruefung-sollzahl.sh  sucht dasselbe und vergleicht die Zahl der Eintraege mit der Sollzahl
#
# Vier Zustaende, jeder mit erwartetem Ergebnis der Pruefung:
#   1 vorher      Pakete leer, Pruefung zaehlt nur Treffer   -> gruen (faelschlich, das ist der Fall)
#   2 aufgedeckt  Pakete leer, Pruefung mit Sollzahl         -> rot (0 von 3)
#   3 nachher     Pakete vollstaendig, Pruefung mit Sollzahl -> gruen (3 von 3)
#   4 Mutante     ein Eintrag fehlt, Pruefung mit Sollzahl   -> rot (2 von 3)
# Jeder Zustand prueft Exit-Status (gruen 0, rot genau 1) und die Meldung genau.
# Exit 0 nur, wenn alle vier Zustaende wie erwartet ausfallen. Ein Fehler beim Aufbau bricht den
# Lauf mit Exit != 0 ab und zaehlt nicht als Rot-Beweis. bash 3.2.
#
# Aufruf:  praxisfaelle/pf-29-pruefung-ohne-sollzahl/nachstellen.sh

set -euo pipefail
export LC_ALL=C
dir=$(mktemp -d) || { echo "mktemp gescheitert" >&2; exit 2; }
trap 'rm -rf "$dir"' EXIT
cd "$dir" || exit 2

printf '%s\n' 'birne|Frage zur Lagerung' 'kirsche|Frage zur Ernte' 'quitte|Frage zum Schnitt' > quelle.txt

cat > bauen.sh <<'BAUEN'
#!/usr/bin/env bash
# bauen.sh <ungeteilt|geteilt>: je Fall ein Paket. Zu einem unbekannten Fall gibt es keine Zeile
# in der Quelle; das Paket entsteht trotzdem und bleibt leer, ohne Fehlermeldung.
set -euo pipefail
faelle="birne kirsche quitte"
rm -rf pakete; mkdir pakete
paket() { awk -F'|' -v fall="$1" '$1 == fall' quelle.txt > "pakete/$1.txt"; }
case "$1" in
  ungeteilt) for fall in "$faelle"; do paket "$fall"; done ;;  # ein Durchlauf mit der ganzen Liste
  geteilt)   for fall in $faelle; do paket "$fall"; done ;;    # ein Durchlauf je Fall
  *) echo "unbekannte Bauart: $1" >&2; exit 2 ;;
esac
BAUEN

cat > pruefung-treffer.sh <<'TREFFER'
#!/usr/bin/env bash
# Exit 0 = kein verbotener Inhalt gefunden, 1 = Treffer, 2 = Fehler.
set -euo pipefail
rc=0
cat pakete/*.txt > alles.tmp || exit 2
treffer=$(grep -c 'VERTRAULICH' alles.tmp) || rc=$?
[ "$rc" -le 1 ] || { echo "grep scheitert (Exit $rc)" >&2; exit 2; }
echo "verbotene Inhalte: $treffer"
[ "$treffer" -eq 0 ] || exit 1
TREFFER

cat > pruefung-sollzahl.sh <<'SOLLZAHL'
#!/usr/bin/env bash
# pruefung-sollzahl.sh <soll>: wie pruefung-treffer.sh, dazu muss die Zahl der Eintraege stimmen.
# Die Sollzahl kommt vom Aufrufer, nicht aus dem Bau: Sonst waere sie mit ihm zusammen falsch.
set -euo pipefail
rc=0
meldung=$(./pruefung-treffer.sh) || rc=$?
[ "$rc" -le 1 ] || exit 2
eintraege=$(awk 'NF {n++} END {print n+0}' alles.tmp) || exit 2
echo "$meldung, Eintraege: $eintraege von $1"
[ "$rc" -eq 0 ] && [ "$eintraege" -eq "$1" ] || exit 1
SOLLZAHL
chmod +x bauen.sh pruefung-treffer.sh pruefung-sollzahl.sh

ok=0; fehl=0
# zustand <name> <rot|gruen> <erwartete Meldung> <befehl ...>
zustand() {
  local name="$1" erwartet="$2" soll="$3" ausgabe code soll_code
  shift 3
  # if statt "; code=$?": Unter bash -e endet der erwartete Fehlerstatus 1 nicht den Lauf.
  if ausgabe=$("$@" 2>&1); then code=0; else code=$?; fi
  if [ "$erwartet" = gruen ]; then soll_code=0; else soll_code=1; fi
  if [ "$code" -eq "$soll_code" ] && [ "$ausgabe" = "$soll" ]; then
    printf '  ok    %-13s %-5s %s\n' "$name" "$erwartet" "$ausgabe"; ok=$((ok+1))
  else
    printf '  FEHL  %-13s erwartet %s (%s), Exit %s: %s\n' "$name" "$erwartet" "$soll" "$code" "$ausgabe"
    fehl=$((fehl+1))
  fi
}

echo "PF-29 im Mini-Repo (synthetisch):"

# Vorprobe: Die Treffer-Pruefung schlaegt bei einem verbotenen Inhalt an. Ihr Gruen in Zustand 1
# liegt also an den leeren Paketen und nicht daran, dass sie gar nichts erkennt.
./bauen.sh geteilt
echo 'birne|VERTRAULICH' >> pakete/birne.txt
if ./pruefung-treffer.sh > vorprobe.txt; then code=0; else code=$?; fi
[ "$code" -eq 1 ] || { echo "Vorprobe: Treffer-Pruefung erkennt verbotenen Inhalt nicht (Exit $code)" >&2; exit 2; }

./bauen.sh ungeteilt
zustand "1 vorher" gruen "verbotene Inhalte: 0" ./pruefung-treffer.sh
echo "        (dieses Gruen ist falsch: Die Pakete sind leer, geprueft wurde nichts)"
zustand "2 aufgedeckt" rot "verbotene Inhalte: 0, Eintraege: 0 von 3" ./pruefung-sollzahl.sh 3

./bauen.sh geteilt
zustand "3 nachher" gruen "verbotene Inhalte: 0, Eintraege: 3 von 3" ./pruefung-sollzahl.sh 3

: > pakete/kirsche.txt
zustand "4 Mutante" rot "verbotene Inhalte: 0, Eintraege: 2 von 3" ./pruefung-sollzahl.sh 3

echo "$ok ok, $fehl fehlgeschlagen"
[ "$fehl" -eq 0 ]
