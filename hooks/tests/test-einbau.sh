#!/usr/bin/env bash
# test-einbau.sh — Die Befehlsbloecke der Anleitungen ausfuehren, statt sie nur zu lesen
#
# Quelle sind die ```bash-Bloecke aus README.md und hooks/README.md, gezogen, nicht abgeschrieben.
# Sie laufen in Wegwerf-Projekten unter bash und so, wie man sie einfuegt: ueber stdin im
# interaktiven zsh (Standard-Shell auf macOS). Das liest "#" NICHT als Kommentar; ein Kommentar
# hinter einem Befehl wird zu Argumenten oder bricht den Block ab.
#
# Geprueft wird:
#   - kein Kommentar in einem Block;
#   - jeder Einbaublock (beginnt mit "neu() {"): leeres Projekt vollstaendig, Hooks
#     ausfuehrbar, Exit 0; vorhandene Dateien unveraendert und jede gemeldet;
#   - alle Bloecke einer Datei nacheinander in einer Sitzung: keine Fehlermeldung.
# Attrappen: brew (schreibt seine Argumente auf), test-guard.sh und herkunft-check.sh (eigene
# Suiten, hier zaehlt nur, dass der Aufruf ankommt).
#
# Aufruf:  hooks/tests/test-einbau.sh [REPO]     Standard: dieses Repo
# Rueckgabe: 0 = alles stimmt, 1 = Abweichung, 2 = Pruefung nicht moeglich.

set -uo pipefail
repo="$(cd "${1:-$(dirname "$0")/../..}" && pwd)" || exit 2
command -v zsh >/dev/null || { echo "Abbruch: zsh fehlt" >&2; exit 2; }
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_TEMPLATE_DIR=
bestanden=0 fehl=0

ergebnis() {  # Bezeichnung, Abweichungen (leer = ok)
  if [ -z "$2" ]; then printf '  ok    %s\n' "$1"; bestanden=$((bestanden+1))
  else printf '  FEHL  %s:%s\n' "$1" "$2"; fehl=$((fehl+1)); fi
}

# Bloecke ablegen: <datei>-<nr>.block, Einbaubloecke zusaetzlich als .einbau; je Datei alle als .alle
python3 - "$repo" "$tmp" > "$tmp/kommentare" <<'PY' || { echo "Abbruch: Bloecke nicht lesbar" >&2; exit 2; }
import pathlib, re, sys
repo, ziel = map(pathlib.Path, sys.argv[1:])
einbau = 0
for name, kurz in (("README.md", "README"), ("hooks/README.md", "hooks-README")):
    bloecke, offen = [], None
    for nr, zeile in enumerate((repo / name).read_text(encoding="utf-8").splitlines(), 1):
        zaun = re.match(r"\s*```(\w*)", zeile)
        if zaun and offen is None:
            offen = (zaun[1], nr, [])
        elif zaun:
            if offen[0] in ("bash", "sh", "zsh", "shell"):
                bloecke.append(offen[1:])
            offen = None
        elif offen is not None:
            offen[2].append(zeile)
            ohne_text = re.sub(r"'[^']*'|\"[^\"]*\"", "", zeile)
            if offen[0] in ("bash", "sh", "zsh", "shell") and re.search(r"(^|\s)#", ohne_text):
                print(f"{name}:{nr}")
    for nr, zeilen in bloecke:
        if zeilen[0].startswith("neu()"):
            (ziel / f"{kurz}-Z{nr}.einbau").write_text("\n".join(zeilen) + "\n", encoding="utf-8")
            einbau += 1
    (ziel / f"{kurz}.alle").write_text("\n".join("\n".join(z) for _, z in bloecke) + "\n", encoding="utf-8")
sys.exit(0 if einbau else 1)
PY

mkdir "$tmp/bin"
printf '#!/bin/sh\necho "$*" >> "%s/brew"\n' "$tmp" > "$tmp/bin/brew"; chmod +x "$tmp/bin/brew"

neues_projekt() {
  rm -rf "$tmp/projekt" "$tmp/brew"; mkdir "$tmp/projekt"
  cp -R "$repo/hooks" "$repo/werkzeuge" "$repo/vorlagen" "$repo/commands" "$tmp/projekt/"
  for f in hooks/tests/test-guard.sh werkzeuge/herkunft-check.sh; do
    printf '#!/bin/sh\necho Attrappe\n' > "$tmp/projekt/$f"
  done
  git init -q "$tmp/projekt" && mkdir -p "$tmp/projekt/.git/hooks"
}
laufen() {  # Shell, Block; Ausgabe in $tmp/aus, Rueckgabe der Shell
  case "$1" in
    bash) (cd "$tmp/projekt" && PATH="$tmp/bin:$PATH" bash) ;;
    zsh)  (cd "$tmp/projekt" && PATH="$tmp/bin:$PATH" zsh -f -i) ;;
  esac < "$2" > "$tmp/aus" 2>&1
}
shellfehler() { grep -aqiE 'command not found|parse error|syntax error|not a directory|No such file|does not exist' "$tmp/aus"; }

echo "Anleitungen:"
ergebnis "kein Kommentar in einem Befehlsblock" "$(tr '\n' ' ' < "$tmp/kommentare" | sed 's/^\(.\)/ \1/')"

for shell in bash zsh; do
  echo "Unter $shell:"
  for block in "$tmp"/*.einbau; do
    name=$(basename "$block" .einbau)
    sed -n 's/^neu \([^ ]*\) \([^ ]*\) .*/\1 \2/p' "$block" > "$tmp/ziele"
    [ -s "$tmp/ziele" ] || { ergebnis "$name" " keine Ziele gefunden"; continue; }

    neues_projekt; laufen "$shell" "$block"; code=$?; ab=""
    [ "$code" = 0 ] || ab="$ab Exit $code;"
    while read -r quelle ziel; do
      cmp -s "$tmp/projekt/$quelle" "$tmp/projekt/$ziel" || { ab="$ab $ziel fehlt;"; continue; }
      # Ausfuehrbar sein muessen Skripte und Git-Hooks, egal was im Block steht.
      case "$ziel" in *.sh|.git/hooks/*) [ -x "$tmp/projekt/$ziel" ] ;; *) [ ! -x "$tmp/projekt/$ziel" ] ;; esac \
        || ab="$ab $ziel hat falsche Rechte;"
    done < "$tmp/ziele"
    if grep -q '^brew ' "$block" && [ "$(cat "$tmp/brew" 2>/dev/null)" != "install gitleaks" ]; then
      ab="$ab brew bekommt \"$(cat "$tmp/brew" 2>/dev/null)\";"
    fi
    grep -aq 'VORHANDEN, nicht kopiert: [.]' "$tmp/aus" && ab="$ab meldet vorhandene Datei;"
    ergebnis "$name, leeres Projekt: alles angelegt" "$ab"

    neues_projekt; ab=""
    while read -r _ ziel; do
      mkdir -p "$(dirname "$tmp/projekt/$ziel")"; echo "eigener Inhalt $ziel" > "$tmp/projekt/$ziel"
    done < "$tmp/ziele"
    laufen "$shell" "$block"
    while read -r _ ziel; do
      [ "$(cat "$tmp/projekt/$ziel")" = "eigener Inhalt $ziel" ] || ab="$ab $ziel ueberschrieben;"
      grep -aqF "VORHANDEN, nicht kopiert: $ziel" "$tmp/aus" || ab="$ab $ziel nicht gemeldet;"
    done < "$tmp/ziele"
    ergebnis "$name, vorhandene Dateien: unveraendert und gemeldet" "$ab"
  done
  for alle in "$tmp"/*.alle; do
    neues_projekt; laufen "$shell" "$alle"; ab=""
    shellfehler && ab=" $(grep -aoiE '[a-z]+: .*(command not found|parse error|syntax error|not a directory|No such file|does not exist).*' "$tmp/aus" | head -3 | tr '\n' ';')"
    ergebnis "$(basename "$alle" .alle), alle Bloecke nacheinander: keine Fehlermeldung" "$ab"
  done
done

echo
echo "$bestanden bestanden, $fehl fehlgeschlagen"
[ "$fehl" = 0 ]
