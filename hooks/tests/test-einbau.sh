#!/usr/bin/env bash
# test-einbau.sh — Die Befehlsbloecke der Anleitungen ausfuehren, statt sie nur zu lesen
#
# Quelle sind die ```bash-Bloecke aus README.md und hooks/README.md, gezogen, nicht abgeschrieben.
# Sie laufen in Wegwerf-Projekten unter bash und so, wie man sie einfuegt: ueber stdin im
# interaktiven zsh (Standard-Shell auf macOS). Das liest "#" NICHT als Kommentar; ein Kommentar
# hinter einem Befehl wird zu Argumenten oder bricht den Block ab.
#
# Was die Bloecke tun sollen, steht hier fest in erwartet() und aufrufe(), nicht aus den
# Anleitungen abgeleitet: Fehlt dort eine Zeile, ein Aufruf oder ein ganzer Block, ist der Test rot.
#
# Geprueft wird (mit umask 077):
#   - Zahl der Bloecke je Datei, kein Kommentar in einem Block;
#   - jeder Block, der Dateien anlegt: leeres Projekt vollstaendig und nichts darueber hinaus, Rechte
#     genau, Exit 0; vorhandene Dateien, gueltige und tote Symlinks: Bytes, Rechte und Linkziel
#     unveraendert, jede gemeldet; ein zweiter Lauf ergaenzt nur, was fehlt;
#   - alle Bloecke einer Datei nacheinander in einer Sitzung: keine Fehlermeldung, eine vorhandene
#     Begriffsliste bleibt;
#   - welche Werkzeuge aufgerufen werden, mit Argumenten und Reihenfolge.
# Danach Gegenproben: veraenderte Anleitungen, die der Test ablehnen muss.
# Attrappen schreiben ihre Aufrufe auf: brew, test-guard.sh und herkunft-check.sh (eigene Suiten).
#
# Aufruf:  hooks/tests/test-einbau.sh [REPO]     Standard: dieses Repo. Mit REPO ohne Gegenproben.
# Rueckgabe: 0 = alles stimmt, 1 = Abweichung, 2 = Pruefung nicht moeglich.

set -uo pipefail
repo="$(cd "${1:-$(dirname "$0")/../..}" && pwd)" || exit 2
command -v zsh >/dev/null || { echo "Abbruch: zsh fehlt" >&2; exit 2; }
# Ohne Vorlage beachtet mktemp auf macOS TMPDIR nicht.
tmp=$(mktemp -d "${TMPDIR:-/tmp}/test-einbau.XXXXXX"); trap 'rm -rf "$tmp"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_TEMPLATE_DIR=
bestanden=0 fehl=0

ergebnis() {  # Bezeichnung, Abweichungen (leer = ok)
  if [ -z "$2" ]; then printf '  ok    %s\n' "$1"; bestanden=$((bestanden+1))
  else printf '  FEHL  %s:%s\n' "$1" "$(echo "$2" | tr '\n' ' ')"; fehl=$((fehl+1)); fi
}

# Bloecke mit Dateien: <Datei>-<Nummer des Blocks in der Datei>
bloecke="README-1 README-2 README-5 README-6 hooks-README-1"
erwartet() {  # Block: Quelle, Ziel, Rechte
  case "$1" in
    README-1|hooks-README-1) echo "hooks/guard-geschuetzte-daten.sh .claude/hooks/guard-geschuetzte-daten.sh 755
hooks/stop-git-status.sh .claude/hooks/stop-git-status.sh 755
hooks/settings.json.vorlage .claude/settings.json 644
hooks/geschuetzte-pfade.vorlage .claude/geschuetzte-pfade 644
hooks/pre-commit.vorlage .git/hooks/pre-commit 755
hooks/pre-merge-commit.vorlage .git/hooks/pre-merge-commit 755
hooks/gitleaks.toml.vorlage .gitleaks.toml 644"
      [ "$1" = README-1 ] || echo "hooks/ci-secret-scan.yml.vorlage .github/workflows/secret-scan.yml 644" ;;
    README-2) echo "vorlagen/PLAN.md docs/plan/PLAN.md 644
vorlagen/sprint-NN.md docs/plan/sprint-NN.md 644
commands/README.md .claude/commands/README.md 644
commands/review-aenderungen.md .claude/commands/review-aenderungen.md 644
commands/sprint-abschliessen.md .claude/commands/sprint-abschliessen.md 644
commands/sprint-planen.md .claude/commands/sprint-planen.md 644
commands/sprint-starten.md .claude/commands/sprint-starten.md 644" ;;
    README-5) echo "hooks/guard-geschuetzte-daten.sh .codex/hooks/guard-geschuetzte-daten.sh 755
hooks/codex-hooks.json.vorlage .codex/hooks.json 644
hooks/geschuetzte-pfade.vorlage .codex/geschuetzte-pfade 644" ;;
    README-6) echo "hooks/guard-geschuetzte-daten.sh .githooks/guard-geschuetzte-daten.sh 755
hooks/geschuetzte-pfade.vorlage .geschuetzte-pfade 644
hooks/gitleaks.toml.vorlage .gitleaks.toml 644
hooks/pre-commit.vorlage .git/hooks/pre-commit 755
hooks/pre-merge-commit.vorlage .git/hooks/pre-merge-commit 755" ;;
  esac
}
aufrufe() {  # Block oder Datei: Werkzeugaufrufe in dieser Reihenfolge
  case "$1" in
    README-1) printf 'brew install gitleaks\nhooks/tests/test-guard.sh\n' ;;
    README-6|hooks-README-1|hooks-README) echo "brew install gitleaks" ;;
    README) printf '%s\n' "brew install gitleaks" hooks/tests/test-guard.sh werkzeuge/herkunft-check.sh \
              "werkzeuge/herkunft-check.sh praxisfaelle" "brew install gitleaks" ;;
  esac
}

# Bloecke ablegen: <Datei>-<Nummer>.block, je Datei alle zusammen als <Datei>.alle
python3 - "$repo" "$tmp" > "$tmp/befunde" <<'PY' || { echo "Abbruch: Bloecke nicht lesbar" >&2; exit 2; }
import pathlib, re, sys

def kommentar(text):
    """Nummern der Zeilen (ab 0) mit einem Kommentar: "#" am Wortanfang ausserhalb von Anfuehrungszeichen."""
    treffer, zeile, quote, vorher, n = [], 0, "", "\n", 0
    while n < len(text):
        c = text[n]
        if c == "\\" and quote != "'":      # Das naechste Zeichen ist woertlich gemeint.
            zeile += text[n + 1:n + 2] == "\n"
            vorher, n = "x", n + 2
            continue
        if quote:
            quote = "" if c == quote else quote
        elif c in "'\"":
            quote = c
        elif c == "#" and vorher in " \t\n;&|()":
            treffer.append(zeile)
            n = text.find("\n", n)
            if n < 0:
                break
            c = "\n"
        zeile += c == "\n"
        vorher, n = c, n + 1
    return treffer

for text, soll in ((r"""printf '%s\n' "a \" # b" """, []), (r"""echo "a \\" # b""", [0]), (r"""echo 'a \' # b""", [0]),
                   (r"echo \# a", []), ("echo ${x#y} $# a#b", []), ("# a\necho b", [0]), ("echo 'a\n# b'\necho c # d", [2]),
                   ("echo a;# b", [0]), ("echo a \\\n # b", [1])):
    if kommentar(text) != soll:
        print(f"erkennung {text!r} ergibt {kommentar(text)} statt {soll};")

repo, ziel = map(pathlib.Path, sys.argv[1:])
for name, kurz, anzahl in (("README.md", "README", 6), ("hooks/README.md", "hooks-README", 3)):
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
    if len(bloecke) != anzahl:
        print(f"anzahl {name}: {len(bloecke)} statt {anzahl};")
    for n, (nr, zeilen) in enumerate(bloecke, 1):
        text = "\n".join(zeilen) + "\n"
        (ziel / f"{kurz}-{n}.block").write_text(text, encoding="utf-8")
        for k in kommentar(text):
            print(f"kommentar {name}:{nr + 1 + k};")
    (ziel / f"{kurz}.alle").write_text("".join("\n".join(z) + "\n" for _, z in bloecke), encoding="utf-8")
PY

attrappe() {  # Datei, Name im Protokoll
  printf '#!/bin/sh\necho "%s${*:+ $*}" >> "%s/aufrufe"\n' "$2" "$tmp" > "$1"; chmod +x "$1"
}
mkdir "$tmp/bin"; attrappe "$tmp/bin/brew" brew

neues_projekt() {
  rm -rf "$tmp/projekt" "$tmp/fremd"; mkdir "$tmp/projekt" "$tmp/fremd"
  cp -R "$repo/hooks" "$repo/werkzeuge" "$repo/vorlagen" "$repo/commands" "$tmp/projekt/"
  for f in hooks/tests/test-guard.sh werkzeuge/herkunft-check.sh; do
    attrappe "$tmp/projekt/$f" "$f"
  done
  git init -q "$tmp/projekt" && mkdir -p "$tmp/projekt/.git/hooks"
}
laufen() {  # Shell, Block; Ausgabe in $tmp/aus, Rueckgabe der Shell
  : > "$tmp/aufrufe"
  case "$1" in
    bash) (umask 077; cd "$tmp/projekt" && PATH="$tmp/bin:$PATH" bash) ;;
    zsh)  (umask 077; cd "$tmp/projekt" && PATH="$tmp/bin:$PATH" zsh -f -i) ;;
  esac < "$2" > "$tmp/aus" 2>&1
}
shellfehler() { grep -aqiE 'command not found|parse error|syntax error|not a directory|No such file|does not exist' "$tmp/aus"; }

rechte() { stat -c %a "$1" 2>/dev/null || stat -f %Lp "$1"; }  # GNU, sonst BSD
# Ohne Zeilenanfang: zsh schreibt seine Eingabeaufforderung vor die erste Meldung.
gemeldet() { grep -aqF "VORHANDEN, nicht kopiert: $1" "$tmp/aus"; }
neu_angelegt() {  # Quelle, Ziel, Rechte: gibt Abweichungen aus
  if [ -L "$tmp/projekt/$2" ] || ! cmp -s "$tmp/projekt/$1" "$tmp/projekt/$2"; then echo " $2 fehlt;"; return; fi
  [ "$(rechte "$tmp/projekt/$2")" = "$3" ] || echo " $2 hat Rechte $(rechte "$tmp/projekt/$2") statt $3;"
}
richtig_aufgerufen() {  # Block oder Datei: gibt Abweichungen aus
  aufrufe "$1" | cmp -s - "$tmp/aufrufe" || echo " Aufrufe sind \"$(tr '\n' ',' < "$tmp/aufrufe")\";"
}
gelungen() {  # Exit-Code, Block: gibt Abweichungen aus
  [ "$1" = 0 ] || echo " Exit $1;"
  richtig_aufgerufen "$2"
}
bestand() { (cd "$tmp/projekt" && find . ! -type d | sed 's#^[.]/##' | sort); }
befund() { sed -n "s/^$1 / /p" "$tmp/befunde"; }

echo "Anleitungen:"
ergebnis "Kommentarerkennung beachtet Escapes und Anfuehrungszeichen" "$(befund erkennung)"
ergebnis "Zahl der Befehlsbloecke" "$(befund anzahl)"
ergebnis "kein Kommentar in einem Befehlsblock" "$(befund kommentar)"

for shell in bash zsh; do
  echo "Unter $shell:"
  for name in $bloecke; do
    block="$tmp/$name.block"; erwartet "$name" > "$tmp/ziele"
    [ -f "$block" ] || { ergebnis "$name, Block vorhanden" " fehlt"; continue; }

    neues_projekt; bestand > "$tmp/vorher"
    laufen "$shell" "$block"; ab="$(gelungen $? "$name")"
    while read -r quelle ziel soll; do ab="$ab$(neu_angelegt "$quelle" "$ziel" "$soll")"; done < "$tmp/ziele"
    zuviel=$(bestand | grep -vxF -f "$tmp/vorher" | grep -vxF "$(cut -d' ' -f2 "$tmp/ziele")")
    [ -z "$zuviel" ] || ab="$ab legt unerwartet an: $zuviel;"
    gemeldet "" && ab="$ab meldet vorhandene Datei;"
    ergebnis "$name, leeres Projekt: alles angelegt, Rechte genau" "$ab"

    # Zweiter Lauf im selben Projekt: Die zuletzt angelegte Datei fehlt wieder, der Rest ist da.
    letztes=$(tail -1 "$tmp/ziele" | cut -d' ' -f2)
    rm -f "$tmp/projekt/$letztes"; laufen "$shell" "$block"; ab="$(gelungen $? "$name")"
    while read -r quelle ziel soll; do
      ab="$ab$(neu_angelegt "$quelle" "$ziel" "$soll")"
      if [ "$ziel" = "$letztes" ]; then gemeldet "$ziel" && ab="$ab $ziel gemeldet;"
      else gemeldet "$ziel" || ab="$ab $ziel nicht gemeldet;"; fi
    done < "$tmp/ziele"
    ergebnis "$name, zweiter Lauf: Fehlendes ergaenzt, Rest gemeldet" "$ab"

    # Ohne Zeilenende am Schluss und mit Rechten, die ein Block nie vergibt.
    neues_projekt
    while read -r _ ziel _; do
      mkdir -p "$(dirname "$tmp/projekt/$ziel")"
      printf 'eigener Inhalt %s' "$ziel" > "$tmp/projekt/$ziel"; chmod 640 "$tmp/projekt/$ziel"
    done < "$tmp/ziele"
    laufen "$shell" "$block"; ab="$(gelungen $? "$name")"
    while read -r _ ziel _; do
      printf 'eigener Inhalt %s' "$ziel" | cmp -s - "$tmp/projekt/$ziel" || ab="$ab $ziel veraendert;"
      [ "$(rechte "$tmp/projekt/$ziel")" = 640 ] || ab="$ab $ziel hat neue Rechte;"
      gemeldet "$ziel" || ab="$ab $ziel nicht gemeldet;"
    done < "$tmp/ziele"
    ergebnis "$name, vorhandene Dateien: unveraendert und gemeldet" "$ab"

    for art in gueltige tote; do
      neues_projekt; nr=0
      while read -r _ ziel _; do
        nr=$((nr+1)); mkdir -p "$(dirname "$tmp/projekt/$ziel")"; ln -s "$tmp/fremd/$nr" "$tmp/projekt/$ziel"
        [ $art = tote ] || { printf 'fremd %s' $nr > "$tmp/fremd/$nr"; chmod 640 "$tmp/fremd/$nr"; }
      done < "$tmp/ziele"
      laufen "$shell" "$block"; ab="$(gelungen $? "$name")"; nr=0
      while read -r _ ziel _; do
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
  for name in README hooks-README; do
    neues_projekt; laufen "$shell" "$tmp/$name.alle"; ab="$(richtig_aufgerufen "$name")"
    shellfehler && ab="$ab $(grep -aoiE '[a-z]+: .*(command not found|parse error|syntax error|not a directory|No such file|does not exist).*' "$tmp/aus" | head -3 | tr '\n' ';')"
    if [ $name = README ]; then
      for liste in begriffe begriffe-infrastruktur; do
        cmp -s "$tmp/projekt/werkzeuge/herkunft-$liste.vorlage" "$tmp/projekt/.herkunft-$liste" || ab="$ab .herkunft-$liste fehlt;"
        printf 'eigene Liste' > "$tmp/projekt/.herkunft-$liste"
      done
      laufen "$shell" "$tmp/$name.alle"
      for liste in begriffe begriffe-infrastruktur; do
        printf 'eigene Liste' | cmp -s - "$tmp/projekt/.herkunft-$liste" || ab="$ab .herkunft-$liste ueberschrieben;"
      done
    fi
    ergebnis "$name, alle Bloecke nacheinander: keine Fehlermeldung" "$ab"
  done
done

gegenprobe() {  # Bezeichnung, erwarteter Text im Fehler, Mindestzahl, Datei oder "beide", Text, Ersatz
  rm -rf "$tmp/gegen"; mkdir "$tmp/gegen"
  cp -R "$repo/README.md" "$repo/hooks" "$repo/werkzeuge" "$repo/vorlagen" "$repo/commands" "$tmp/gegen/"
  python3 - "$tmp/gegen" "$4" "$5" "$6" <<'PY' || { echo "Abbruch: Gegenprobe nicht anwendbar: $1" >&2; exit 2; }
import pathlib, sys
ordner, welche, alt, neu = sys.argv[1:]
for name in ("README.md", "hooks/README.md") if welche == "beide" else (welche,):
    datei = pathlib.Path(ordner, name)
    text = datei.read_text(encoding="utf-8")
    if alt not in text:
        sys.exit(1)
    datei.write_text(text.replace(alt, neu), encoding="utf-8")
PY
  bash "$0" "$tmp/gegen" > "$tmp/gegen.aus" 2>&1; code=$?
  # Gezaehlt wird je Shell und Block einmal.
  rot=$(awk '/^Unter /{shell=$2} /^  FEHL /{print shell, $0}' "$tmp/gegen.aus" | grep -F -- "$2" | sed 's/,.*//' | sort -u | wc -l)
  if [ $code = 1 ] && [ "$rot" -ge "$3" ]; then
    printf '  rot   %-30s %s\n' "$1" "$(grep -F -- "$2" "$tmp/gegen.aus" | head -1 | cut -c9-150)"; bestanden=$((bestanden+1))
  else printf '  BLIND %s (rot: %s, verlangt %s)\n' "$1" "$rot" "$3"; fehl=$((fehl+1)); fi
}
if [ $# = 0 ]; then
  echo "Gegenproben (muessen rot sein, je betroffenem Block unter beiden Shells):"
  meldung='echo "VORHANDEN, nicht kopiert: $2"; return 0'
  zeile=$'\n'
  gegenprobe "falsche Rechte" "statt 755" 8 beide 'chmod "$3" "$2"' 'chmod 777 "$2"'
  gegenprobe "chmod vergessen" "hat Rechte" 10 beide ' && chmod "$3" "$2"' ''
  gegenprobe "Symlink geloescht" "tote Symlinks" 10 beide "$meldung" "[ -L \"\$2\" ] && rm \"\$2\"; $meldung"
  gegenprobe "Meldung unterdrueckt" "nicht gemeldet" 10 beide "$meldung" "[ -L \"\$2\" ] || $meldung"
  gegenprobe "vorhandene Rechte geaendert" "hat neue Rechte" 10 beide "$meldung" "chmod 777 \"\$2\"; $meldung"
  gegenprobe "Vorhandenes ueberschrieben" "veraendert" 10 beide "$meldung" ":"
  gegenprobe "neu-Zeile entfernt" "stop-git-status.sh fehlt" 4 beide \
    "neu hooks/stop-git-status.sh .claude/hooks/stop-git-status.sh 755$zeile" ''
  gegenprobe "Commands nicht kopiert" "sprint-planen.md fehlt" 2 README.md 'neu "$datei" ".claude/$datei" 644' 'false'
  gegenprobe "Sprint-Block mit cp" "PLAN.md veraendert" 2 README.md \
    'neu vorlagen/PLAN.md docs/plan/PLAN.md 644' 'mkdir -p docs/plan; cp vorlagen/PLAN.md docs/plan/'
  gegenprobe "Begriffsliste ueberschrieben" ".herkunft-begriffe ueberschrieben" 2 README.md '[ -e .herkunft-begriffe ] || ' ''
  gegenprobe "Aufruf brew fehlt" "Aufrufe sind" 10 beide "brew install gitleaks$zeile" ''
  gegenprobe "Aufruf Guard-Suite fehlt" "Aufrufe sind" 4 README.md "hooks/tests/test-guard.sh$zeile\`\`\`" '```'
  gegenprobe "Aufruf Herkunft fehlt" "Aufrufe sind" 2 README.md "werkzeuge/herkunft-check.sh$zeile\`\`\`" '```'
  gegenprobe "Argument praxisfaelle fehlt" "Aufrufe sind" 2 README.md 'herkunft-check.sh praxisfaelle' 'herkunft-check.sh'
  gegenprobe "Block fehlt" "5 statt 6" 1 README.md "\`\`\`bash${zeile}[ -e .herkunft-begriffe ]" "\`\`\`text${zeile}[ -e .herkunft-begriffe ]"
  gegenprobe "Kommentar im Block" "README.md:" 1 README.md "brew install gitleaks$zeile" "brew install gitleaks # Hinweis$zeile"
fi

echo
echo "$bestanden bestanden, $fehl fehlgeschlagen"
[ "$fehl" = 0 ]
