#!/usr/bin/env bash
# PF-05 nachstellen: Eine Beschreibung verspricht mehr Schutz, als geprueft ist.
#
# Baut ein synthetisches Mini-Repo in einem frischen Temp-Ordner:
#   README.md         Schutzaussagen in der Form "- blockt: <name>"
#   sperre.sh         eine kleine Sperre fuer zerstoererische Befehle (Exit 1 = gesperrt)
#   tests.txt         je Zeile "<name>|<befehl>": dieser Befehl muss gesperrt werden
#   aussagen-check.sh ordnet jede Aussage der README einem Test zu und fuehrt ihn aus
#
# Vier Zustaende, jeder mit erwartetem Ergebnis des Aussagen-Checks:
#   1 vorher      README verspricht drei Sperren, getestet und gesperrt sind zwei  -> rot
#   2 nachher     README auf das Gepruefte beschraenkt                             -> gruen
#   3 Mutante A   ein Test fehlt wieder                                             -> rot
#   4 Mutante B   die Sperre laesst einen getesteten Befehl durch                   -> rot
# Exit 0 nur, wenn alle vier Zustaende wie erwartet ausfallen. bash 3.2.
#
# Aufruf:  praxisfaelle/pf-05-seite-verspricht-mehr-als-repo/nachstellen.sh

set -uo pipefail
repo=$(mktemp -d) || { echo "mktemp gescheitert" >&2; exit 2; }
trap 'rm -rf "$repo"' EXIT
cd "$repo" || exit 2

cat > sperre.sh <<'SPERRE'
#!/usr/bin/env bash
# Sperrt rekursives Loeschen und das Entfernen ungetrackter Dateien. Exit 1 = gesperrt.
befehl="$*"
case "$befehl" in
  "rm -r "*|"rm -rf "*|"rm -fr "*) exit 1 ;;
  "git clean -f"*) exit 1 ;;
esac
exit 0
SPERRE
chmod +x sperre.sh

cat > tests.txt <<'TESTS'
rekursives-loeschen|rm -rf build
ungetrackte-dateien|git clean -fdx
TESTS

cat > aussagen-check.sh <<'CHECK'
#!/usr/bin/env bash
# Jede Schutzaussage "- blockt: <name>" der README braucht einen Test mit diesem Namen,
# und die Sperre muss den Befehl des Tests tatsaechlich sperren. Exit 0 = jede Aussage belegt.
set -uo pipefail
fehler=0
while IFS= read -r name; do
  zeile=$(grep -E "^${name}\|" tests.txt | head -n 1)
  if [ -z "$zeile" ]; then
    echo "Aussage ohne Test: $name"; fehler=$((fehler+1)); continue
  fi
  befehl="${zeile#*|}"
  if ./sperre.sh $befehl; then
    echo "Aussage, aber Befehl nicht gesperrt: $name ($befehl)"; fehler=$((fehler+1))
  fi
done < <(sed -n 's/^- blockt: //p' README.md)
[ "$fehler" -eq 0 ]
CHECK
chmod +x aussagen-check.sh

readme() {
  printf '# Sperre fuer zerstoererische Befehle\n\nDie Sperre:\n\n' > README.md
  local n
  for n in "$@"; do printf -- '- blockt: %s\n' "$n" >> README.md; done
}

ok=0; fehl=0
zustand() {
  local name="$1" erwartet="$2" ausgabe code
  # if statt "; code=$?": Auch unter bash -e endet der erwartete Fehlerstatus nicht den Lauf.
  if ausgabe=$(./aussagen-check.sh 2>&1); then code=0; else code=$?; fi
  if { [ "$erwartet" = rot ] && [ "$code" -ne 0 ]; } || { [ "$erwartet" = gruen ] && [ "$code" -eq 0 ]; }; then
    printf '  ok    %-12s %-5s %s\n' "$name" "$erwartet" "${ausgabe:-(keine Meldung)}"; ok=$((ok+1))
  else
    printf '  FEHL  %-12s erwartet %s, Exit %s %s\n' "$name" "$erwartet" "$code" "$ausgabe"; fehl=$((fehl+1))
  fi
}

echo "PF-05 im Mini-Repo (synthetisch):"
readme rekursives-loeschen ungetrackte-dateien loeschen-per-find
zustand "1 vorher" rot

readme rekursives-loeschen ungetrackte-dateien
zustand "2 nachher" gruen

grep -v '^ungetrackte-dateien|' tests.txt > tests.neu && mv tests.neu tests.txt
zustand "3 Mutante A" rot

printf 'rekursives-loeschen|rm -rf build\nungetrackte-dateien|git clean -fdx\n' > tests.txt
sed 's/^  "git clean -f"\*) exit 1 ;;$//' sperre.sh > sperre.neu && mv sperre.neu sperre.sh && chmod +x sperre.sh
zustand "4 Mutante B" rot

echo "$ok ok, $fehl fehlgeschlagen"
[ "$fehl" -eq 0 ]
