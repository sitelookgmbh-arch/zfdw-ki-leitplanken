#!/usr/bin/env bash
# test-einbau.sh — Die Befehlsbloecke der Anleitungen ausfuehren, statt sie nur zu lesen
#
# Quelle sind die ```bash-Bloecke aus README.md und hooks/README.md, gezogen, nicht abgeschrieben.
# Sie laufen in Wegwerf-Projekten unter bash und so, wie man sie einfuegt: ueber stdin im
# interaktiven zsh (Standard-Shell auf macOS). Das liest "#" NICHT als Kommentar; ein Kommentar
# hinter einem Befehl wird zu Argumenten oder bricht den Block ab.
#
# Geprueft wird (mit umask 077):
#   - kein Kommentar in einem Block;
#   - jeder Einbaublock (beginnt mit "neu() {"): leeres Projekt vollstaendig, Rechte genau 755
#     (Skripte, Git-Hooks) bzw. 644, Exit 0; vorhandene Dateien, gueltige und tote Symlinks: Bytes,
#     Rechte und Linkziel unveraendert, jede gemeldet; ein zweiter Lauf ergaenzt nur, was fehlt;
#   - alle Bloecke einer Datei nacheinander in einer Sitzung: keine Fehlermeldung.
# Danach Gegenproben: veraenderte Anleitungen, die der Test ablehnen muss.
# Attrappen: brew (schreibt seine Argumente auf), test-guard.sh und herkunft-check.sh (eigene
# Suiten, hier zaehlt nur, dass der Aufruf ankommt).
#
# Aufruf:  hooks/tests/test-einbau.sh [REPO]     Standard: dieses Repo. Mit REPO ohne Gegenproben.
# Rueckgabe: 0 = alles stimmt, 1 = Abweichung, 2 = Pruefung nicht moeglich.

set -uo pipefail
repo="$(cd "${1:-$(dirname "$0")/../..}" && pwd)" || exit 2
command -v zsh >/dev/null || { echo "Abbruch: zsh fehlt" >&2; exit 2; }
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_TEMPLATE_DIR=
bestanden=0 fehl=0

ergebnis() {  # Bezeichnung, Abweichungen (leer = ok)
  if [ -z "$2" ]; then printf '  ok    %s\n' "$1"; bestanden=$((bestanden+1))
  else printf '  FEHL  %s:%s\n' "$1" "$(echo "$2" | tr '\n' ' ')"; fehl=$((fehl+1)); fi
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
  rm -rf "$tmp/projekt" "$tmp/fremd"; mkdir "$tmp/projekt" "$tmp/fremd"
  cp -R "$repo/hooks" "$repo/werkzeuge" "$repo/vorlagen" "$repo/commands" "$tmp/projekt/"
  for f in hooks/tests/test-guard.sh werkzeuge/herkunft-check.sh; do
    printf '#!/bin/sh\necho Attrappe\n' > "$tmp/projekt/$f"
  done
  git init -q "$tmp/projekt" && mkdir -p "$tmp/projekt/.git/hooks"
}
laufen() {  # Shell, Block; Ausgabe in $tmp/aus, Rueckgabe der Shell
  rm -f "$tmp/brew"
  case "$1" in
    bash) (umask 077; cd "$tmp/projekt" && PATH="$tmp/bin:$PATH" bash) ;;
    zsh)  (umask 077; cd "$tmp/projekt" && PATH="$tmp/bin:$PATH" zsh -f -i) ;;
  esac < "$2" > "$tmp/aus" 2>&1
}
shellfehler() { grep -aqiE 'command not found|parse error|syntax error|not a directory|No such file|does not exist' "$tmp/aus"; }

rechte() { stat -c %a "$1" 2>/dev/null || stat -f %Lp "$1"; }  # GNU, sonst BSD
# Ohne Zeilenanfang: zsh schreibt seine Eingabeaufforderung vor die erste Meldung.
gemeldet() { grep -aqF "VORHANDEN, nicht kopiert: $1" "$tmp/aus"; }
neu_angelegt() {  # Quelle, Ziel: gibt Abweichungen aus. Rechte nach Art der Datei, nicht aus dem Block.
  if [ -L "$tmp/projekt/$2" ] || ! cmp -s "$tmp/projekt/$1" "$tmp/projekt/$2"; then echo " $2 fehlt;"; return; fi
  case "$2" in *.sh|.git/hooks/*) soll=755 ;; *) soll=644 ;; esac
  [ "$(rechte "$tmp/projekt/$2")" = $soll ] || echo " $2 hat Rechte $(rechte "$tmp/projekt/$2") statt $soll;"
}
gelungen() {  # Exit-Code, Block: gibt Abweichungen aus
  [ "$1" = 0 ] || echo " Exit $1;"
  if grep -q '^brew ' "$2" && [ "$(cat "$tmp/brew" 2>/dev/null)" != "install gitleaks" ]; then
    echo " brew bekommt \"$(cat "$tmp/brew" 2>/dev/null)\";"
  fi
}

echo "Anleitungen:"
ergebnis "kein Kommentar in einem Befehlsblock" "$(tr '\n' ' ' < "$tmp/kommentare" | sed 's/^\(.\)/ \1/')"

for shell in bash zsh; do
  echo "Unter $shell:"
  for block in "$tmp"/*.einbau; do
    name=$(basename "$block" .einbau)
    sed -n 's/^neu \([^ ]*\) \([^ ]*\) .*/\1 \2/p' "$block" > "$tmp/ziele"
    [ -s "$tmp/ziele" ] || { ergebnis "$name" " keine Ziele gefunden"; continue; }

    neues_projekt; laufen "$shell" "$block"; ab="$(gelungen $? "$block")"
    while read -r quelle ziel; do ab="$ab$(neu_angelegt "$quelle" "$ziel")"; done < "$tmp/ziele"
    gemeldet . && ab="$ab meldet vorhandene Datei;"
    ergebnis "$name, leeres Projekt: alles angelegt, Rechte genau" "$ab"

    # Zweiter Lauf im selben Projekt: Die zuletzt angelegte Datei fehlt wieder, der Rest ist da.
    letztes=$(tail -1 "$tmp/ziele"); letztes=${letztes#* }
    rm -f "$tmp/projekt/$letztes"; laufen "$shell" "$block"; ab="$(gelungen $? "$block")"
    while read -r quelle ziel; do
      ab="$ab$(neu_angelegt "$quelle" "$ziel")"
      if [ "$ziel" = "$letztes" ]; then gemeldet "$ziel" && ab="$ab $ziel gemeldet;"
      else gemeldet "$ziel" || ab="$ab $ziel nicht gemeldet;"; fi
    done < "$tmp/ziele"
    ergebnis "$name, zweiter Lauf: Fehlendes ergaenzt, Rest gemeldet" "$ab"

    # Ohne Zeilenende am Schluss und mit Rechten, die ein Block nie vergibt.
    neues_projekt
    while read -r _ ziel; do
      mkdir -p "$(dirname "$tmp/projekt/$ziel")"
      printf 'eigener Inhalt %s' "$ziel" > "$tmp/projekt/$ziel"; chmod 640 "$tmp/projekt/$ziel"
    done < "$tmp/ziele"
    laufen "$shell" "$block"; ab="$(gelungen $? "$block")"
    while read -r _ ziel; do
      printf 'eigener Inhalt %s' "$ziel" | cmp -s - "$tmp/projekt/$ziel" || ab="$ab $ziel veraendert;"
      [ "$(rechte "$tmp/projekt/$ziel")" = 640 ] || ab="$ab $ziel hat neue Rechte;"
      gemeldet "$ziel" || ab="$ab $ziel nicht gemeldet;"
    done < "$tmp/ziele"
    ergebnis "$name, vorhandene Dateien: unveraendert und gemeldet" "$ab"

    for art in gueltige tote; do
      neues_projekt; nr=0
      while read -r _ ziel; do
        nr=$((nr+1)); mkdir -p "$(dirname "$tmp/projekt/$ziel")"; ln -s "$tmp/fremd/$nr" "$tmp/projekt/$ziel"
        [ $art = tote ] || { printf 'fremd %s' $nr > "$tmp/fremd/$nr"; chmod 640 "$tmp/fremd/$nr"; }
      done < "$tmp/ziele"
      laufen "$shell" "$block"; ab="$(gelungen $? "$block")"; nr=0
      while read -r _ ziel; do
        nr=$((nr+1))
        [ -L "$tmp/projekt/$ziel" ] && [ "$(readlink "$tmp/projekt/$ziel")" = "$tmp/fremd/$nr" ] \
          || ab="$ab Symlink $ziel veraendert;"
        if [ $art = tote ]; then [ ! -e "$tmp/fremd/$nr" ] || ab="$ab durch $ziel geschrieben;"
        else
          printf 'fremd %s' $nr | cmp -s - "$tmp/fremd/$nr" || ab="$ab durch $ziel geschrieben;"
          [ "$(rechte "$tmp/fremd/$nr")" = 640 ] || ab="$ab Ziel von $ziel hat neue Rechte;"
        fi
        gemeldet "$ziel" || ab="$ab $ziel nicht gemeldet;"
      done < "$tmp/ziele"
      ergebnis "$name, $art Symlinks: unveraendert und gemeldet" "$ab"
    done
  done
  for alle in "$tmp"/*.alle; do
    neues_projekt; laufen "$shell" "$alle"; ab=""
    shellfehler && ab=" $(grep -aoiE '[a-z]+: .*(command not found|parse error|syntax error|not a directory|No such file|does not exist).*' "$tmp/aus" | head -3 | tr '\n' ';')"
    ergebnis "$(basename "$alle" .alle), alle Bloecke nacheinander: keine Fehlermeldung" "$ab"
  done
done

gegenprobe() {  # Bezeichnung, erwarteter Text im Fehler, Text in den Anleitungen, Ersatz
  rm -rf "$tmp/gegen"; mkdir "$tmp/gegen"
  cp -R "$repo/README.md" "$repo/hooks" "$repo/werkzeuge" "$repo/vorlagen" "$repo/commands" "$tmp/gegen/"
  python3 - "$tmp/gegen" "$3" "$4" <<'PY' || { echo "Abbruch: Gegenprobe nicht anwendbar: $1" >&2; exit 2; }
import pathlib, sys
ordner, alt, neu = sys.argv[1:]
for name in ("README.md", "hooks/README.md"):
    datei = pathlib.Path(ordner, name)
    text = datei.read_text(encoding="utf-8")
    if alt not in text:
        sys.exit(1)
    datei.write_text(text.replace(alt, neu), encoding="utf-8")
PY
  bash "$0" "$tmp/gegen" > "$tmp/gegen.aus" 2>&1; code=$?
  # Rot muss jeder Einbaublock sein, unter beiden Shells.
  rot=$(awk '/^Unter /{shell=$2} /^  FEHL .*-Z/{print shell, $0}' "$tmp/gegen.aus" | grep -F -- "$2" | sed 's/,.*//' | sort -u | wc -l)
  if [ $code = 1 ] && [ "$rot" -eq $((2*einbau)) ]; then
    printf '  rot   %-28s %s\n' "$1" "$(grep -F -- "$2" "$tmp/gegen.aus" | head -1 | cut -c9-150)"; bestanden=$((bestanden+1))
  else printf '  BLIND %s (rot: %s von %s)\n' "$1" "$rot" $((2*einbau)); fehl=$((fehl+1)); fi
}
if [ $# = 0 ]; then
  echo "Gegenproben (muessen fuer jeden Einbaublock unter beiden Shells rot sein):"
  einbau=$(ls "$tmp"/*.einbau | wc -l)
  meldung='echo "VORHANDEN, nicht kopiert: $2"; return 0'
  gegenprobe "falsche Rechte" "statt 755" 'chmod "$3" "$2"' 'chmod 777 "$2"'
  gegenprobe "chmod vergessen" "hat Rechte" ' && chmod "$3" "$2"' ''
  gegenprobe "Symlink geloescht" "tote Symlinks" "$meldung" "[ -L \"\$2\" ] && rm \"\$2\"; $meldung"
  gegenprobe "Meldung unterdrueckt" "nicht gemeldet" "$meldung" "[ -L \"\$2\" ] || $meldung"
  gegenprobe "vorhandene Rechte geaendert" "hat neue Rechte" "$meldung" "chmod 777 \"\$2\"; $meldung"
  gegenprobe "Vorhandenes ueberschrieben" "veraendert" "$meldung" ":"
fi

echo
echo "$bestanden bestanden, $fehl fehlgeschlagen"
[ "$fehl" = 0 ]
