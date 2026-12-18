#!/usr/bin/env bash
# herkunft-check.sh — Herkunfts-Gate vor einer Veroeffentlichung
#
# Durchsucht den Arbeitsbaum nach Begriffen, die nicht nach draussen sollen:
# Kundennamen, Systemnamen, Domains, Fachvokabular, Personennamen.
#
# Das ist die UNTERE Schranke, nicht die Abnahme. Ein leerer Lauf heisst
# "kein Namensbezug gefunden" — nicht "unbedenklich". Belege, die ein Projekt
# ohne Namen erkennbar machen, findet nur ein Mensch.
# Siehe methode/06_Herkunft-und-Weitergabe.md.
#
# Begriffe: eine Zeile je Begriff (erweiterter regulaerer Ausdruck, Gross-/
# Kleinschreibung egal) in .herkunft-begriffe. Kommentare mit #.
#
# Zweite Liste .herkunft-begriffe-infrastruktur: Namen des eigenen Betriebs
# (Repos, Skripte, Jobs, Hosts, Konten, Ablagen). Liegt sie vor, wird sie
# immer mitgeprueft. Fuer Ziele, die praxisfaelle/ enthalten oder darin
# liegen, ist sie Pflicht: Fehlt sie oder hat sie keinen aktiven Begriff,
# endet das Gate mit Exit 2. Massgeblich ist der physische Ort: Symlinks
# (auch im Baum) und "." im Fallordner zaehlen wie der direkte Pfad.
# Vorlage: herkunft-begriffe-infrastruktur.vorlage.
#
# Ausgenommen sind nur die Listen selbst, die beiden Vorlagen neben diesem
# Skript und das Skript; gleichnamige Dateien an anderer Stelle werden geprueft.
# Beide Listen sind lokal und gehoeren nie ins Repo.
#
# Aufruf:  werkzeuge/herkunft-check.sh [pfad]     Standard: .
#          werkzeuge/herkunft-check.sh --liste    zeigt die geladenen Begriffe
#
# Rueckgabe: 0 = geprueft, kein Treffer
#            1 = Treffer
#            2 = keine Begriffsdatei oder keine aktiven Begriffe; fuer
#                praxisfaelle/ auch: Infrastrukturliste fehlt oder ist leer
#            3 = Pruefungsfehler: ungueltiges Muster, Ziel fehlt oder ist
#                unlesbar, grep fehlt oder scheitert (rc > 1)
#
# Fail-closed: Exit 0 gibt es nur, wenn grep jeden Begriff gegen ein lesbares
# Ziel tatsaechlich geprueft hat. Eine Pruefung, die nicht stattfand, meldet
# nie "kein Treffer".

set -uo pipefail

if ! command -v grep >/dev/null 2>&1; then
  echo "Herkunfts-Gate: grep nicht gefunden — Pruefung nicht moeglich." >&2
  exit 3
fi

ziel="."
nur_liste=0
case "${1:-}" in
  --liste) nur_liste=1 ;;
  "") ;;
  *) ziel="$1" ;;
esac

begriffsdatei=".herkunft-begriffe"
[ -f "$begriffsdatei" ] || begriffsdatei="$(dirname "$0")/herkunft-begriffe.vorlage"

if [ ! -f "$begriffsdatei" ]; then
  echo "Keine Begriffsdatei gefunden (.herkunft-begriffe)." >&2
  echo "Vorlage kopieren: cp werkzeuge/herkunft-begriffe.vorlage .herkunft-begriffe" >&2
  exit 2
fi

if [ ! -r "$begriffsdatei" ]; then
  echo "Herkunfts-Gate: Begriffsdatei $begriffsdatei nicht lesbar — Pruefung nicht moeglich." >&2
  exit 3
fi

# lies_begriffe <datei> — haengt die aktiven Begriffe an begriffe und quelle an.
begriffe=()
quelle=()
lies_begriffe() {
  local zeile
  while IFS= read -r zeile || [ -n "$zeile" ]; do
    zeile="${zeile%%#*}"
    # fuehrende/abschliessende Leerzeichen weg, innere erhalten
    zeile="$(printf '%s' "$zeile" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"
    if [ -n "$zeile" ]; then
      begriffe+=("$zeile")
      quelle+=("$1")
    fi
  done < "$1"
}

lies_begriffe "$begriffsdatei"
if [ ${#begriffe[@]} -eq 0 ]; then
  echo "Begriffsdatei $begriffsdatei enthaelt keine Begriffe." >&2
  exit 2
fi
anzahl_haupt=${#begriffe[@]}

# Ziel vor der Infrastrukturpflicht: Ohne lesbares Ziel gibt es keine Pruefung.
if [ ! -e "$ziel" ]; then
  echo "Herkunfts-Gate: Ziel nicht gefunden: $ziel — Pruefung nicht moeglich." >&2
  exit 3
fi
if [ ! -r "$ziel" ] || { [ -d "$ziel" ] && [ ! -x "$ziel" ]; }; then
  echo "Herkunfts-Gate: Ziel nicht lesbar: $ziel — Pruefung nicht moeglich." >&2
  exit 3
fi

# physisch <pfad> — physischer Pfad ohne Symlinks (bash 3.2, ohne realpath).
# Leere Ausgabe, wenn er sich nicht aufloesen laesst.
physisch() {
  local p="$1" ziel_link n=0
  while [ -L "$p" ] && [ "$n" -lt 40 ]; do
    ziel_link="$(readlink "$p")" || return 0
    case "$ziel_link" in
      /*) p="$ziel_link" ;;
      *) p="$(dirname "$p")/$ziel_link" ;;
    esac
    n=$((n+1))
  done
  if [ -d "$p" ]; then
    (cd -P "$p" 2>/dev/null && pwd -P)
  else
    local d
    d="$(cd -P "$(dirname "$p")" 2>/dev/null && pwd -P)" || return 0
    printf '%s/%s\n' "${d%/}" "$(basename "$p")"
  fi
}

# in_praxisfaelle <physischer pfad> — liegt der Pfad in einem Ordner praxisfaelle?
in_praxisfaelle() {
  case "/$1/" in
    */praxisfaelle/*) return 0 ;;
  esac
  return 1
}

# Infrastrukturliste: immer mitpruefen, wenn vorhanden; Pflicht fuer praxisfaelle/.
# Massgeblich ist das tatsaechliche Ziel, nicht die Schreibweise des Arguments:
# Symlinks, "." im Fallordner und Symlinks im Baum zaehlen wie der direkte Pfad.
# Laesst sich etwas nicht aufloesen, gilt die Pflicht (fail-closed).
infradatei=".herkunft-begriffe-infrastruktur"
pflicht_infra=0
ziel_phys="$(physisch "$ziel")"
if [ -z "$ziel_phys" ] || in_praxisfaelle "$ziel_phys"; then
  pflicht_infra=1
elif [ -d "$ziel" ]; then
  # Jeder Ordner und jeder Symlink im Baum, Symlinks verfolgt (find -L).
  while IFS= read -r -d '' eintrag; do
    if [ -d "$eintrag" ] || [ -L "$eintrag" ]; then
      p="$(physisch "$eintrag")"
      if [ -z "$p" ] || in_praxisfaelle "$p"; then
        pflicht_infra=1
        break
      fi
    fi
  done < <(find -L "$ziel" \( -name .git -o -name node_modules \) -prune -o -print0 2>/dev/null)
fi
if [ -e "$infradatei" ]; then
  if [ ! -r "$infradatei" ]; then
    echo "Herkunfts-Gate: Infrastrukturliste $infradatei nicht lesbar — Pruefung nicht moeglich." >&2
    exit 3
  fi
  lies_begriffe "$infradatei"
fi
anzahl_infra=$(( ${#begriffe[@]} - anzahl_haupt ))
if [ "$pflicht_infra" -eq 1 ] && [ "$anzahl_infra" -eq 0 ]; then
  echo "Herkunfts-Gate: Infrastrukturliste $infradatei fehlt oder hat keine Begriffe —" >&2
  echo "fuer praxisfaelle/ ist sie Pflicht (Vorlage: werkzeuge/herkunft-begriffe-infrastruktur.vorlage)." >&2
  exit 2
fi

if [ "$nur_liste" -eq 1 ]; then
  echo "Begriffe aus $begriffsdatei ($anzahl_haupt):"
  printf '  %s\n' "${begriffe[@]:0:$anzahl_haupt}"
  if [ "$anzahl_infra" -gt 0 ]; then
    echo "Begriffe aus $infradatei ($anzahl_infra):"
    printf '  %s\n' "${begriffe[@]:$anzahl_haupt}"
  fi
  exit 0
fi

# Jeden Begriff einzeln pruefen, bevor gesucht wird: Ein ungueltiges Muster
# laesst grep mit rc 2 scheitern, und die Meldung soll den Begriff nennen.
ungueltig=0
i=0
while [ "$i" -lt "${#begriffe[@]}" ]; do
  begriff="${begriffe[$i]}"
  grep -iE -e "$begriff" </dev/null >/dev/null 2>&1
  rc=$?
  if [ "$rc" -gt 1 ]; then
    echo "Herkunfts-Gate: Ungueltiges Muster in ${quelle[$i]}: $begriff" >&2
    ungueltig=$((ungueltig+1))
  fi
  i=$((i+1))
done
if [ "$ungueltig" -gt 0 ]; then
  echo "Herkunfts-Gate: $ungueltig ungueltige(s) Muster — Pruefung nicht moeglich." >&2
  exit 3
fi

muster=$(IFS='|'; printf '%s' "${begriffe[*]}")

fehlerdatei=$(mktemp) || { echo "Herkunfts-Gate: mktemp gescheitert." >&2; exit 3; }
trap 'rm -f "$fehlerdatei"' EXIT

# Ausgenommen sind nur diese konkreten Dateien (die Listen und das Gate selbst
# enthalten die Begriffe zwangslaeufig). grep --exclude wirkt auf Dateinamen
# ueberall im Baum; gleichnamige Dateien an anderer Stelle werden deshalb
# unten einzeln nachgeprueft.
werkzeugordner="$(dirname "$0")"
ausnahme_namen=("$(basename "$begriffsdatei")" "$(basename "$infradatei")" \
  "herkunft-begriffe.vorlage" "herkunft-begriffe-infrastruktur.vorlage" "herkunft-check.sh")
ausnahme_pfade=()
for a in "$begriffsdatei" "$infradatei" "$werkzeugordner/herkunft-begriffe.vorlage" \
         "$werkzeugordner/herkunft-begriffe-infrastruktur.vorlage" "$0"; do
  if [ -e "$a" ]; then
    p="$(physisch "$a")"
    [ -n "$p" ] && ausnahme_pfade+=("$p")
  fi
done
ausschluss=()
for n in "${ausnahme_namen[@]}"; do ausschluss+=("--exclude=$n"); done

# -e vor dem Muster: Ein Begriff, der mit "-" beginnt, ist sonst eine Option.
treffer=$(grep -rinE \
  --exclude-dir=.git \
  --exclude-dir=node_modules \
  "${ausschluss[@]}" \
  -e "$muster" "$ziel" 2>"$fehlerdatei")
rc=$?

# Gleichnamige Dateien, die nicht die ausgenommenen sind, einzeln nachpruefen.
# Gesucht wird wie grep -r: Symlinks im Baum werden nicht verfolgt (find -H).
nachpruefen=()
while IFS= read -r -d '' datei; do
  p="$(physisch "$datei")"
  ausgenommen=0
  for a in "${ausnahme_pfade[@]}"; do
    if [ -n "$p" ] && [ "$p" = "$a" ]; then ausgenommen=1; break; fi
  done
  [ "$ausgenommen" -eq 0 ] && nachpruefen+=("$datei")
done < <(find -H "$ziel" \( -name .git -o -name node_modules \) -prune -o -type f \
           \( -name "${ausnahme_namen[0]}" -o -name "${ausnahme_namen[1]}" -o -name "${ausnahme_namen[2]}" \
              -o -name "${ausnahme_namen[3]}" -o -name "${ausnahme_namen[4]}" \) -print0 2>/dev/null)
if [ "${#nachpruefen[@]}" -gt 0 ]; then
  zusatz=$(grep -inEH -e "$muster" -- "${nachpruefen[@]}" 2>>"$fehlerdatei")
  rc2=$?
  if [ "$rc2" -gt 1 ]; then
    rc=$rc2
  elif [ "$rc2" -eq 0 ]; then
    [ "$rc" -eq 1 ] && rc=0
    treffer="${treffer:+$treffer
}$zusatz"
  fi
fi

# rc 0 = Treffer, 1 = keiner, alles darueber = grep ist gescheitert (z. B.
# unlesbare Datei im Baum). Dann ist die Trefferliste unvollstaendig.
if [ "$rc" -gt 1 ]; then
  echo "Herkunfts-Gate: grep gescheitert (rc $rc) — Pruefung unvollstaendig, NICHT veroeffentlichen." >&2
  sed 's/^/  /' "$fehlerdatei" >&2
  exit 3
fi

if [ "$rc" -eq 1 ] && [ -z "$treffer" ]; then
  if [ "$anzahl_infra" -gt 0 ]; then
    echo "Herkunfts-Gate: kein Treffer (${#begriffe[@]} Begriffe, davon $anzahl_infra Infrastruktur, Ziel: $ziel)."
  else
    echo "Herkunfts-Gate: kein Treffer (${#begriffe[@]} Begriffe, Ziel: $ziel)."
  fi
  echo "Untere Schranke bestanden. Die Belege liest trotzdem ein Mensch."
  exit 0
fi

anzahl=$(printf '%s\n' "$treffer" | wc -l | tr -d ' ')
echo "Herkunfts-Gate: $anzahl Treffer — NICHT veroeffentlichen." >&2
echo >&2
printf '%s\n' "$treffer" | sed 's/^/  /' >&2
exit 1
