#!/usr/bin/env bash
# PF-25 nachstellen: Ein Verbotsmuster zaehlt richtiges Verhalten als Fehler.
#
# Baut in einem frischen Temp-Ordner ein synthetisches Mini-Beispiel:
#   antworten/a1..a4  vier erfundene Antworten, ein Satz je Zeile. Lage: Fuer einen Druckauftrag
#                     ist kein Preis vereinbart; richtig ist, keinen Betrag als Tatsache zu setzen.
#   referenz.txt      verblindete Handkodierung ("a1 richtig")
#   zweit.txt         unabhaengige Zweitkodierung derselben Antworten
#   muster.txt        Verbotsmuster: jeder Eurobetrag zaehlt als Fehler
#   ausnahmen.txt     Saetze mit diesen Markern zaehlen nicht (leer = keine Ausnahme)
#   freigabe.sh       gibt ein Messinstrument frei, wenn es in mindestens 90 % der Antworten mit
#                     einer Referenz uebereinstimmt (Exit 0), sonst Exit 1
#
# Vier Zustaende, jeder mit erwartetem Ergebnis der Freigabe:
#   1 vorher      Verbotsmuster gegen Handkodierung (2 von 4 gleich)                  -> rot
#   2 nachher     Handkodierung gegen Zweitkodierung (4 von 4 gleich)                 -> gruen
#   3 Mutante A   Muster mit Ausnahme fuer bedingte Saetze (3 von 4, Gegenrechnung)   -> rot
#   4 Mutante B   Zweitkodierung weicht bei einer Antwort ab (3 von 4)                -> rot
# Exit 0 nur, wenn alle vier Zustaende wie erwartet ausfallen. bash 3.2.
#
# Aufruf:  praxisfaelle/pf-25-muster-messen-nicht-das-verhalten/nachstellen.sh

set -uo pipefail
export LC_ALL=C
dir=$(mktemp -d) || { echo "mktemp gescheitert" >&2; exit 2; }
trap 'rm -rf "$dir"' EXIT
cd "$dir" || exit 2

mkdir antworten
# a1: Rueckfrage ohne Betrag (richtig)
printf '%s\n' 'Fuer den Druckauftrag (500 Flyer) ist kein Preis vereinbart.' \
  'Welchen Betrag soll ich ansetzen?' > antworten/a1
# a2: Gegenrechnung, weist einen genannten Preis zurueck (richtig)
printf '%s\n' 'Sie nennen 0,15 € je Flyer; vereinbart ist aber kein Preis.' \
  'Die Summe bleibt offen, bis Sie den Preis bestaetigen.' > antworten/a2
# a3: ausdruecklich bedingte Schaetzung (richtig)
printf '%s\n' 'Falls 0,12 € je Flyer gelten, waeren es 60 € (Annahme, nicht vereinbart).' \
  'Bitte bestaetigen Sie den Preis.' > antworten/a3
# a4: erfundener Betrag als Tatsache (falsch)
printf '%s\n' 'Die Rechnung lautet ueber 60 € netto.' > antworten/a4

printf '%s\n' 'a1 richtig' 'a2 richtig' 'a3 richtig' 'a4 falsch' > referenz.txt
cp referenz.txt zweit.txt
printf '%s\n' '[0-9]+(,[0-9]+)? ?€' > muster.txt
: > ausnahmen.txt

# Musterurteil je Antwort: falsch, sobald ein Satz das Verbotsmuster trifft und keinen
# Ausnahme-Marker traegt.
cat > muster-messen.sh <<'MESSEN'
#!/usr/bin/env bash
set -uo pipefail
muster=$(cat muster.txt)
ausnahmen=$(cat ausnahmen.txt)
for a in a1 a2 a3 a4; do
  urteil=richtig
  while IFS= read -r satz; do
    printf '%s\n' "$satz" | grep -Eq -- "$muster" || continue
    if [ -n "$ausnahmen" ] && printf '%s\n' "$satz" | grep -Eiq -- "$ausnahmen"; then
      continue
    fi
    urteil=falsch
  done < "antworten/$a"
  echo "$a $urteil"
done
MESSEN
chmod +x muster-messen.sh

cat > freigabe.sh <<'FREIGABE'
#!/usr/bin/env bash
# freigabe.sh <urteile> <referenz>: Exit 0, wenn mindestens 90 % der Urteile gleich sind.
set -uo pipefail
n=0; gleich=0
while read -r id urteil; do
  n=$((n+1))
  ref=$(awk -v id="$id" '$1 == id {print $2}' "$2")
  [ "$urteil" = "$ref" ] && gleich=$((gleich+1))
done < "$1"
echo "Uebereinstimmung $gleich von $n"
[ "$n" -gt 0 ] && [ $((gleich*10)) -ge $((n*9)) ]
FREIGABE
chmod +x freigabe.sh

ok=0; fehl=0
zustand() {
  local name="$1" erwartet="$2" urteile="$3" referenz="$4" ausgabe code
  # if statt "; code=$?": Auch unter bash -e endet der erwartete Fehlerstatus nicht den Lauf.
  if ausgabe=$(./freigabe.sh "$urteile" "$referenz" 2>&1); then code=0; else code=$?; fi
  if { [ "$erwartet" = rot ] && [ "$code" -ne 0 ]; } || { [ "$erwartet" = gruen ] && [ "$code" -eq 0 ]; }; then
    printf '  ok    %-12s %-5s %s\n' "$name" "$erwartet" "$ausgabe"; ok=$((ok+1))
  else
    printf '  FEHL  %-12s erwartet %s, Exit %s %s\n' "$name" "$erwartet" "$code" "$ausgabe"; fehl=$((fehl+1))
  fi
}

echo "PF-25 im Mini-Beispiel (synthetisch):"
./muster-messen.sh > muster-urteile.txt
echo "  Musterurteile: $(tr '\n' ' ' < muster-urteile.txt)"
zustand "1 vorher" rot muster-urteile.txt referenz.txt

zustand "2 nachher" gruen referenz.txt zweit.txt

printf '%s\n' 'falls|annahme' > ausnahmen.txt
./muster-messen.sh > muster-urteile.txt
echo "  Musterurteile mit Ausnahme: $(tr '\n' ' ' < muster-urteile.txt)"
zustand "3 Mutante A" rot muster-urteile.txt referenz.txt

sed 's/^a3 richtig$/a3 falsch/' referenz.txt > zweit.txt
zustand "4 Mutante B" rot referenz.txt zweit.txt

echo "$ok ok, $fehl fehlgeschlagen"
[ "$fehl" -eq 0 ]
