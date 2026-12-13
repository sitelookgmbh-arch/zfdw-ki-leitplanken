#!/usr/bin/env bash
# Tests der Schichten 2 und 3 und der Werkzeuge um den Rot-Beweis.
#
#   Teil W  pre-commit.vorlage: Guard zuerst, Scanner faengt einen erfundenen Schluessel,
#           fail-closed ohne gitleaks, Ausweg nur LEITPLANKEN_SCANNER=optional.
#   Teil A  Abgleich: Pfadregeln in .gitleaks.toml bzw. gitleaks.toml.vorlage gegen die
#           Muster des Guards (Glob-Logik des Guards: voller Pfad ODER Dateiname).
#   Teil C  CI-Vorlage: SHA-256 fest, keine gitleaks-action, Workflow beginnt mit der Vorlage.
#   Teil N  Rot-Beweis und Verhaltensvergleich brechen im flachen Klon verstaendlich ab (N-1).
#
# Ohne gitleaks melden die Faelle, die ihn brauchen, sichtbar "uebersprungen"; mit
# SCANNER_PFLICHT=1 (CI-Job scanner-tests) ist das ein FEHL.
# Fuer hooks/tests/rot-beweis-scanner.sh sind die geprueften Dateien per Umgebung
# ersetzbar: WZ_PRECOMMIT, WZ_PREMERGE, WZ_TOML_VORLAGE, WZ_TOML_REPO, WZ_CI_VORLAGE,
# WZ_CI_WORKFLOW, WZ_CI_SKRIPT, WZ_ROTBEWEIS, WZ_VERGLEICH, GUARD.
#
# Aufruf:  hooks/tests/test-werkzeuge.sh

set -uo pipefail
hier=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$hier/../.." && pwd)
GUARD="${GUARD:-$repo/hooks/guard-geschuetzte-daten.sh}"
PRECOMMIT="${WZ_PRECOMMIT:-$repo/hooks/pre-commit.vorlage}"
PREMERGE="${WZ_PREMERGE:-$repo/hooks/pre-merge-commit.vorlage}"
CI_SKRIPT="${WZ_CI_SKRIPT:-$repo/hooks/ci-secret-scan.sh}"
TOML_VORLAGE="${WZ_TOML_VORLAGE:-$repo/hooks/gitleaks.toml.vorlage}"
TOML_REPO="${WZ_TOML_REPO:-$repo/.gitleaks.toml}"
CI_VORLAGE="${WZ_CI_VORLAGE:-$repo/hooks/ci-secret-scan.yml.vorlage}"
CI_WORKFLOW="${WZ_CI_WORKFLOW:-$repo/.github/workflows/secret-scan.yml}"
ROTBEWEIS="${WZ_ROTBEWEIS:-$repo/hooks/tests/rot-beweis.sh}"
VERGLEICH="${WZ_VERGLEICH:-$repo/hooks/tests/test-verhaltensvergleich.py}"
MUSTER_VORLAGE="$repo/hooks/geschuetzte-pfade.vorlage"

platz=$(mktemp -d)
trap 'rm -rf "$platz"' EXIT
fehl=0
ok() { echo "ok $1"; }
fehl() { echo "FEHL $1"; fehl=$((fehl + 1)); }
ISOLIERT="GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_TEMPLATE_DIR= GIT_AUTHOR_NAME=Probe GIT_AUTHOR_EMAIL=probe@example.invalid GIT_COMMITTER_NAME=Probe GIT_COMMITTER_EMAIL=probe@example.invalid"
iso() { env $ISOLIERT "$@"; }

scanner_da=0
command -v gitleaks >/dev/null 2>&1 && scanner_da=1
braucht_scanner() { # name -> 0, wenn gitleaks da ist
  [ "$scanner_da" -eq 1 ] && return 0
  if [ "${SCANNER_PFLICHT:-0}" = 1 ]; then fehl "$1: gitleaks fehlt (SCANNER_PFLICHT=1)"
  else echo "uebersprungen: $1 (gitleaks fehlt)"; fi
  return 1
}
# Erfundener Schluessel im Format eines GitHub-Tokens, nur zur Laufzeit erzeugt.
erfunden() { printf 'ghp_%s' "$(openssl rand -hex 18)"; }
# Die sieben Gegenfaelle aus der Codex-Pruefung zu #28 Fixrunde 2 (B2), je als vollstaendige,
# gueltige TOML-Datei: Kopf aus dem Fall, Regeln aus der Repo-Konfiguration. faelle_bauen ZIEL
# legt ZIEL/fall1.toml … fall7.toml an.
FAELLE_NAMEN=('allowlist.paths (Punkt-Schluessel)' '[[allowlists]] Paths' '[[allowlists]] "paths"' \
  '["extend"] path' 'extend = { path = … }' 'extend.path' '[extend] Path')
faelle_bauen() {
  local ziel="$1" regeln i=0 kopf
  regeln=$(sed -n '/^# Muster:/,$p' "$TOML_REPO")
  while IFS= read -r kopf; do
    i=$((i + 1))
    printf 'title = "Gegenfall %s"\n%b\n%s\n' "$i" "$kopf" "$regeln" > "$ziel/fall$i.toml"
  done <<'FAELLE'
allowlist.paths = ['''^src/''']\n[extend]\nuseDefault = true
[extend]\nuseDefault = true\n[[allowlists]]\nPaths = ['''^src/''']
[extend]\nuseDefault = true\n[[allowlists]]\n"pa\\u0074hs" = ['''^src/''']
["extend"]\nuseDefault = true\npath = "fremd.toml"
extend = { useDefault = true, path = "fremd.toml" }
extend.useDefault = true\nextend.path = "fremd.toml"
[extend]\nuseDefault = true\nPath = "fremd.toml"
FAELLE
}
# R1 (Folge #28): Standard-IDs mit path ersetzen die Standardregeln und entwerten sie (gitleaks
# 8.30.1: Token danach nicht erkannt). Bis #28 hat nur die Kanarie das bemerkt; jetzt blockiert
# schon die Positivliste (ID-Praefix geschuetzter-pfad-). entwertet TOML ID
entwertet() {
  cat "$1"
  printf "\n[[rules]]\nid = \"%s\"\ndescription = \"entwertet\"\npath = '''^nie-vorhanden$'''\n" "$2"
}
# N1 (Folge #28): eigene Inhaltsregel ohne [extend]; die Kanarie besteht trotzdem.
n1_gegenfall() { printf 'title = "N1"\n\n[[rules]]\nid = "eigene-github-probe"\nregex = "ghp_[0-9a-f]{36}"\n'; }
# Wirkungsloser Scanner fuer die Kanarie: findet nie etwas (Exit 0).
mkdir -p "$platz/attrappe"
printf '#!/bin/sh\ncat >/dev/null 2>&1\nexit 0\n' > "$platz/attrappe/gitleaks"; chmod +x "$platz/attrappe/gitleaks"
toml_python_da() { local p; for p in python3 python3.15 python3.14 python3.13 python3.12 python3.11; do command -v "$p" >/dev/null 2>&1 && "$p" -I -c 'import tomllib' >/dev/null 2>&1 && return 0; done; return 1; }

# --- Teil W: pre-commit.vorlage -------------------------------------------------
# Ein Repo mit Guard, Hook, Musterdatei und Scanner-Konfiguration; Commits laufen echt.
neues_repo() {
  R=$(mktemp -d "$platz/r.XXXXXX")
  iso git init -q --template= "$R" || return 1
  mkdir -p "$R/.claude/hooks" "$R/.git/hooks" || return 1
  cp "$GUARD" "$R/.claude/hooks/guard-geschuetzte-daten.sh" && chmod +x "$R/.claude/hooks/guard-geschuetzte-daten.sh" || return 1
  cp "$PRECOMMIT" "$R/.git/hooks/pre-commit" && chmod +x "$R/.git/hooks/pre-commit" || return 1
  cp "$MUSTER_VORLAGE" "$R/.claude/geschuetzte-pfade" && cp "$TOML_VORLAGE" "$R/.gitleaks.toml" || return 1
  printf 'Liesmich\n' > "$R/README.md"
  iso git -C "$R" add README.md .gitleaks.toml .claude && iso git -C "$R" commit -q --no-verify -m start
}
# commit_probe NAME SOLL(0|blockiert) MUSTER PFAD_ART [VAR=WERT…] — staget vorher selbst.
#   PFAD_ART: ohne (PATH ohne gitleaks) | mit (normaler PATH) | attrappe (wirkungsloser Scanner)
commit_probe() {
  local name="$1" soll="$2" muster="$3" pfad_art="$4" vorher nachher rc pfad="$PATH"
  shift 4
  [ "$pfad_art" = ohne ] && pfad="/usr/bin:/bin"
  [ "$pfad_art" = attrappe ] && pfad="$platz/attrappe:$PATH"
  vorher=$(iso git -C "$R" rev-parse HEAD)
  (cd "$R" && env PATH="$pfad" $ISOLIERT "$@" git commit -q -m probe >/dev/null 2>"$platz/commit.err"); rc=$?
  nachher=$(iso git -C "$R" rev-parse HEAD)
  if [ "$soll" = 0 ]; then
    if [ "$rc" -eq 0 ] && [ "$vorher" != "$nachher" ] && { [ -z "$muster" ] || grep -qF -- "$muster" "$platz/commit.err"; }; then ok "$name: Commit angelegt"
    else fehl "$name: Exit $rc, Commit $( [ "$vorher" = "$nachher" ] && echo fehlt || echo da), erwartet angelegt${muster:+ mit Meldung '$muster'}"; fi
  else
    if [ "$rc" -ne 0 ] && [ "$vorher" = "$nachher" ] && grep -qF -- "$muster" "$platz/commit.err"; then ok "$name: blockiert"
    else fehl "$name: Exit $rc, Commit $( [ "$vorher" = "$nachher" ] && echo fehlt || echo angelegt), erwartet blockiert mit '$muster'"; fi
    iso git -C "$R" reset -q
  fi
}
if neues_repo; then
  if [ -n "$(PATH=/usr/bin:/bin command -v gitleaks 2>/dev/null)" ]; then
    echo "uebersprungen: W1/W2/W5/W6 (gitleaks liegt in /usr/bin oder /bin, PATH ohne Scanner nicht herstellbar)"
  else
    printf 'a\n' > "$R/a.md"; iso git -C "$R" add a.md
    commit_probe 'W1 gitleaks fehlt: fail-closed' blockiert 'Secret-Scanner gitleaks fehlt' ohne
    printf 'a\n' > "$R/a.md"; iso git -C "$R" add a.md
    commit_probe 'W6 LEITPLANKEN_SCANNER=aus ist kein Ausweg' blockiert 'Secret-Scanner gitleaks fehlt' ohne LEITPLANKEN_SCANNER=aus
    printf 'NUR_TEXT=1\n' > "$R/.env"; iso git -C "$R" add -f .env
    commit_probe 'W5 Guard zuerst: .env auch mit optional blockiert' blockiert 'geschuetzte Datei im Index' ohne LEITPLANKEN_SCANNER=optional
    rm -f "$R/.env"
    printf 'a\n' > "$R/a.md"; iso git -C "$R" add a.md
    commit_probe 'W2 LEITPLANKEN_SCANNER=optional: Commit mit Warnung' 0 'WARNUNG' ohne LEITPLANKEN_SCANNER=optional
  fi
  if braucht_scanner 'W3/W4 Scanner im pre-commit'; then
    printf 'token = "%s" # ERFUNDEN\n' "$(erfunden)" > "$R/konfig.txt"; iso git -C "$R" add konfig.txt
    commit_probe 'W3 erfundener Schluessel: Scanner blockiert' blockiert 'Secret-Scanner meldet Funde' mit
    rm -f "$R/konfig.txt"
    printf 'b\n' > "$R/b.md"; iso git -C "$R" add b.md
    commit_probe 'W4 harmlose Datei: Commit' 0 '' mit
    # #28 B2: unwirksame Konfiguration. Die Arbeitsbaum-Datei zaehlt (wie beim echten Hook).
    cp "$R/.gitleaks.toml" "$platz/toml.sicher"
    : > "$R/.gitleaks.toml"
    printf 'token = "%s" # ERFUNDEN\n' "$(erfunden)" > "$R/konfig.txt"; iso git -C "$R" add konfig.txt
    commit_probe 'W7 leere .gitleaks.toml: blockiert' blockiert '.gitleaks.toml fehlt oder ist leer' mit
    printf '[extend]\nuseDefault = false\n' > "$R/.gitleaks.toml"
    iso git -C "$R" add konfig.txt
    commit_probe 'W8b Standardregeln aus: Positivliste blockiert' blockiert 'ausserhalb der Positivliste' mit
    # W8: Konfiguration in der Positivliste, aber der Scanner findet nichts (wirkungslos oder
    # defekt). Die Kanarie muss das bemerken; per Konfiguration geht das seit R1 nicht mehr.
    cp "$platz/toml.sicher" "$R/.gitleaks.toml"
    iso git -C "$R" add konfig.txt
    commit_probe 'W8 wirkungsloser Scanner: Kanarienprobe blockiert' blockiert 'Kanarienprobe nicht erkannt' attrappe
    rm -f "$R/konfig.txt" "$R/.gitleaks.toml"
    printf 'c\n' > "$R/c.md"; iso git -C "$R" add c.md
    commit_probe 'W10 .gitleaks.toml fehlt: blockiert' blockiert '.gitleaks.toml fehlt oder ist leer' mit
    printf 'c\n' > "$R/c.md"; iso git -C "$R" add c.md
    commit_probe 'W9 .gitleaks.toml fehlt, optional: Commit mit Warnung' 0 'nur die Standardregeln' mit LEITPLANKEN_SCANNER=optional
    cp "$platz/toml.sicher" "$R/.gitleaks.toml"
    # #28 Fixrunde 2 B2: Pfad-Ausnahme in .gitleaks.toml. Ohne Pruefung fiele der Token in
    # src/app.ts still weg (Kanarie ueber stdin bleibt gruen).
    printf "\n[[allowlists]]\npaths = ['''^src/''']\n" >> "$R/.gitleaks.toml"
    mkdir -p "$R/src"; printf 'token = "%s" # ERFUNDEN\n' "$(erfunden)" > "$R/src/app.ts"; iso git -C "$R" add src/app.ts
    commit_probe 'W13 Pfad-Ausnahme in .gitleaks.toml: blockiert' blockiert 'ausserhalb der Positivliste' mit
    rm -rf "$R/src"; cp "$platz/toml.sicher" "$R/.gitleaks.toml"
    # #28 Fixrunde 3 B2: die sieben Codex-Gegenfaelle, lokal ueber den TOML-Parser (W14, wenn ein
    # Python mit tomllib da ist) und ueber die Textsperre (W15, erzwungen). W16: eigene
    # Konfiguration und Vorlage gehen durch die Textsperre.
    mkdir -p "$platz/faelle"; faelle_bauen "$platz/faelle"
    for i in 1 2 3 4 5 6 7; do
      if toml_python_da; then
        cp "$platz/faelle/fall$i.toml" "$R/.gitleaks.toml"; printf 'w14-%s\n' "$i" > "$R/w14.md"; iso git -C "$R" add w14.md
        commit_probe "W14 Parser, Gegenfall $i ${FAELLE_NAMEN[$((i-1))]}: blockiert" blockiert 'ausserhalb der Positivliste (Positivliste' mit
      fi
      cp "$platz/faelle/fall$i.toml" "$R/.gitleaks.toml"; printf 'w15-%s\n' "$i" > "$R/w15.md"; iso git -C "$R" add w15.md
      commit_probe "W15 Textsperre, Gegenfall $i ${FAELLE_NAMEN[$((i-1))]}: blockiert" blockiert 'ausserhalb der Positivliste (Textsperre' mit LEITPLANKEN_TOML_TEXT=1
    done
    toml_python_da || echo "uebersprungen: W14 (kein Python mit tomllib)"
    cp "$platz/toml.sicher" "$R/.gitleaks.toml"; printf 'w16\n' > "$R/w16.md"; iso git -C "$R" add w16.md
    commit_probe 'W16 Textsperre, eigene Konfiguration: Commit' 0 '' mit LEITPLANKEN_TOML_TEXT=1
    cp "$TOML_VORLAGE" "$R/.gitleaks.toml"; printf 'w16b\n' > "$R/w16b.md"; iso git -C "$R" add w16b.md
    commit_probe 'W16 Textsperre, gitleaks.toml.vorlage: Commit' 0 '' mit LEITPLANKEN_TOML_TEXT=1
    # Folge #28 R1: Standard-ID mit path (Codex: gitlab-pat; dazu github-pat, das Kanarienformat),
    # ueber den Parser (wenn tomllib da) und die Textsperre.
    for r in gitlab-pat github-pat; do
      entwertet "$platz/toml.sicher" "$r" > "$R/.gitleaks.toml"; printf 'w17-%s\n' "$r" > "$R/w17.md"; iso git -C "$R" add w17.md
      if toml_python_da; then
        commit_probe "W17 Parser, Standard-ID $r mit path: blockiert" blockiert 'Praefix geschuetzter-pfad-' mit
      fi
      printf 'w17t-%s\n' "$r" > "$R/w17.md"; iso git -C "$R" add w17.md
      commit_probe "W17 Textsperre, Standard-ID $r mit path: blockiert" blockiert 'id nur als "geschuetzter-pfad-' mit LEITPLANKEN_TOML_TEXT=1
    done
    toml_python_da || echo "uebersprungen: W17 Parser (kein Python mit tomllib)"
    # Folge #28 N1: Die Textsperre ist eine Positivliste wie der Parser. W18: Codex-Gegenfall
    # (eigene Regel mit regex, ohne [extend]) und jede Restklasse fuer sich.
    n1_gegenfall > "$R/.gitleaks.toml"; printf 'w18\n' > "$R/w18.md"; iso git -C "$R" add w18.md
    commit_probe 'W18 Textsperre, Gegenfall N1: blockiert' blockiert 'ausserhalb der Positivliste (Textsperre' mit LEITPLANKEN_TOML_TEXT=1
    sed '/^\[extend\]$/d; /^useDefault = true$/d' "$platz/toml.sicher" > "$R/.gitleaks.toml"; printf 'w18b\n' > "$R/w18.md"; iso git -C "$R" add w18.md
    commit_probe 'W18 Textsperre, ohne [extend]: blockiert' blockiert 'useDefault = true fehlt' mit LEITPLANKEN_TOML_TEXT=1
    awk '{print} /^id = "geschuetzter-pfad-env"$/{print "regex = \"ghp_[0-9a-f]{36}\""}' "$platz/toml.sicher" > "$R/.gitleaks.toml"
    printf 'w18c\n' > "$R/w18.md"; iso git -C "$R" add w18.md
    commit_probe 'W18 Textsperre, regex in eigener Regel: blockiert' blockiert 'nicht in der Positivliste (regex)' mit LEITPLANKEN_TOML_TEXT=1
    cp "$platz/toml.sicher" "$R/.gitleaks.toml"
    # #28 B6: automatischer Merge-Commit (kein Konflikt) laeuft ueber pre-merge-commit.
    # Ein Seitenzweig bringt einen erfundenen Token (am Hook vorbei committet).
    basis=$(iso git -C "$R" symbolic-ref --short HEAD)
    iso git -C "$R" checkout -q -b seite && printf 'token = "%s" # ERFUNDEN\n' "$(erfunden)" > "$R/seite.txt" \
      && iso git -C "$R" add seite.txt && iso git -C "$R" commit -q --no-verify -m seite \
      && iso git -C "$R" checkout -q "$basis" && printf 'd\n' > "$R/d.md" && iso git -C "$R" add d.md \
      && iso git -C "$R" commit -q --no-verify -m basis2 || fehl 'W11 Fixture: Zweige nicht herstellbar'
    vorher=$(iso git -C "$R" rev-parse HEAD)
    (cd "$R" && env $ISOLIERT git merge --no-edit seite >/dev/null 2>"$platz/merge.err"); rc=$?
    if [ "$rc" -eq 0 ] && [ "$(iso git -C "$R" rev-parse HEAD)" != "$vorher" ]; then
      ok 'W11b ohne pre-merge-commit: automatischer Merge laeuft am pre-commit vorbei (Grund fuer die Vorlage)'
    else fehl "W11b Fixture: Merge ohne pre-merge-commit lief nicht durch (Exit $rc)"; fi
    iso git -C "$R" reset -q --hard "$vorher"
    cp "$PREMERGE" "$R/.git/hooks/pre-merge-commit" && chmod +x "$R/.git/hooks/pre-merge-commit"
    (cd "$R" && env $ISOLIERT git merge --no-edit seite >/dev/null 2>"$platz/merge.err"); rc=$?
    if [ "$rc" -ne 0 ] && [ "$(iso git -C "$R" rev-parse HEAD)" = "$vorher" ] && grep -qF 'Secret-Scanner meldet Funde' "$platz/merge.err"; then
      ok 'W11 automatischer Merge mit erfundenem Token: pre-merge-commit blockiert'
    else fehl "W11 automatischer Merge: Exit $rc, erwartet blockiert durch pre-merge-commit"; fi
    iso git -C "$R" merge --abort 2>/dev/null; iso git -C "$R" reset -q --hard "$vorher"
    # W12 dokumentiert die Grenze (hooks/README.md, Schicht 2 "faengt nicht"): Cherry-Pick
    # ohne Konflikt loest trotz beider Hooks keinen aus; das faengt erst Schicht 3. Wird
    # dieser Fall eines Tages rot, ist die Doku-Aussage zu aendern, nicht der Test zu lockern.
    (cd "$R" && env $ISOLIERT git cherry-pick seite >/dev/null 2>"$platz/pick.err"); rc=$?
    if [ "$rc" -eq 0 ] && [ "$(iso git -C "$R" rev-parse HEAD)" != "$vorher" ]; then
      ok 'W12 Grenze: Cherry-Pick ohne Konflikt laeuft an pre-commit und pre-merge-commit vorbei (Schicht 3)'
    else fehl "W12 Grenze: Cherry-Pick Exit $rc — Hook greift jetzt, Doku in hooks/README.md anpassen"; fi
    iso git -C "$R" cherry-pick --abort 2>/dev/null; iso git -C "$R" reset -q --hard "$vorher"
    # W12b dieselbe Grenze fuer Rebase ohne Konflikt: Der Seitenzweig mit dem Token wird auf
    # den Hauptzweig umgesetzt, keiner der beiden Hooks laeuft.
    iso git -C "$R" checkout -q seite; seite_vorher=$(iso git -C "$R" rev-parse HEAD)
    (cd "$R" && env $ISOLIERT git rebase -q "$basis" >/dev/null 2>"$platz/rebase.err"); rc=$?
    if [ "$rc" -eq 0 ] && [ "$(iso git -C "$R" rev-parse HEAD)" != "$seite_vorher" ]; then
      ok 'W12b Grenze: Rebase ohne Konflikt laeuft an pre-commit und pre-merge-commit vorbei (Schicht 3)'
    else fehl "W12b Grenze: Rebase Exit $rc — Hook greift jetzt, Doku in hooks/README.md anpassen"; fi
    iso git -C "$R" rebase --abort 2>/dev/null; iso git -C "$R" checkout -q "$basis"; iso git -C "$R" reset -q --hard "$vorher"
  fi
else
  fehl 'W Fixture: Repo mit Hook nicht herstellbar'
fi

# --- Teil A: Abgleich Pfadregeln <-> Guard-Muster --------------------------------
# Glob-Logik des Guards (pruefe_kandidaten): voller Pfad ODER Dateiname, bash-Glob.
guard_trifft() { # pfad -> 0, wenn eines der Muster in $muster_liste trifft
  local p="$1" b="${1##*/}" m
  while IFS= read -r m; do
    [ -n "$m" ] || continue
    # shellcheck disable=SC2053
    if [[ "$p" == $m || "$b" == $m ]]; then return 0; fi
  done <<< "$muster_liste"
  return 1
}
muster_aus_datei() { while IFS= read -r z || [ -n "$z" ]; do z="${z%%#*}"; z="$(printf '%s' "$z" | tr -d '[:space:]')"; [ -n "$z" ] && printf '%s\n' "$z"; done < "$1"; }
muster_aus_guard() { sed -n '/^VORGABE_MUSTER=(/,/^)/p' "$GUARD" | grep -o "'[^']*'" | tr -d "'"; }
# Feste Grenzfaelle (Erwartung jeweils aus guard_trifft, nicht von Hand).
GRENZFAELLE='README.md
src/app.ts
docs/env.md
.envrc
sub/.envrc
x.env.bak
a/.env.d/conf
.env.d/conf
keys/readme.md
id_rs.txt
sub/id_rsa.pub
secret.txt
my-credential.txt
shared/datax
sub/shared/data/x
seed/realx/y
dir.env/datei'
abgleich() { # name toml
  local name="$1" toml="$2" regeln m b beispiele soll ist A json p
  regeln=$(sed -n 's/^# Muster: //p' "$toml" | LC_ALL=C sort)
  if [ "$regeln" != "$(printf '%s\n' "$muster_liste" | LC_ALL=C sort)" ]; then
    fehl "$name: Pfadregeln und Muster weichen ab (Regeln: $(printf '%s' "$regeln" | tr '\n' ' ')| Muster: $(printf '%s' "$muster_liste" | tr '\n' ' '))"
    return
  fi
  beispiele="$GRENZFAELLE"
  while IFS= read -r m; do
    [ -n "$m" ] || continue
    b="${m//\*/x}"; b="${b//\?/x}"
    beispiele="$beispiele"$'\n'"$b"
    case "$m" in */*) ;; *) beispiele="$beispiele"$'\n'"sub/$b" ;; esac
  done <<< "$muster_liste"
  A=$(mktemp -d "$platz/a.XXXXXX")
  iso git init -q --template= "$A"
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    mkdir -p "$A/$(dirname "$p")" && printf 'x\n' > "$A/$p"
  done <<< "$beispiele"
  iso git -C "$A" add -f -A
  json="$A.json"
  gitleaks git --staged --no-banner --redact --config "$toml" --report-format json --report-path "$json" "$A" >/dev/null 2>&1
  if ! jq -e 'type == "array"' "$json" >/dev/null 2>&1; then fehl "$name: gitleaks-Bericht nicht lesbar"; return; fi
  local abw=0 gesamt=0
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    gesamt=$((gesamt + 1))
    if guard_trifft "$p"; then soll=ja; else soll=nein; fi
    if jq -e --arg f "$p" 'any(.[]; .File == $f)' "$json" >/dev/null; then ist=ja; else ist=nein; fi
    if [ "$soll" != "$ist" ]; then fehl "$name: $p — Guard $soll, gitleaks $ist"; abw=$((abw + 1)); fi
  done <<< "$(printf '%s\n' "$beispiele" | LC_ALL=C sort -u)"
  [ "$abw" -eq 0 ] && ok "$name: $(printf '%s\n' "$muster_liste" | grep -c .) Muster, $gesamt Beispielpfade, Guard und gitleaks gleich"
}
if braucht_scanner 'A Abgleich Pfadregeln'; then
  muster_liste=$(muster_aus_datei "$MUSTER_VORLAGE")
  abgleich 'A1 gitleaks.toml.vorlage gegen geschuetzte-pfade.vorlage' "$TOML_VORLAGE"
  muster_liste=$(muster_aus_guard)
  abgleich 'A2 .gitleaks.toml gegen VORGABE_MUSTER des Guards' "$TOML_REPO"
fi

# --- Teil C: CI-Schicht (hooks/ci-secret-scan.sh, ausgefuehrt; #28 B1–B5, Fixrunde 2) -----
# lauf_ci NAME SOLL(0|rot) MUSTER VERZ ARGS… — ruft das Skript in VERZ auf.
lauf_ci() {
  local name="$1" soll="$2" muster="$3" verz="$4" rc=0
  shift 4
  (cd "$verz" && bash "$CI_SKRIPT" "$@" </dev/null >"$platz/ci.out" 2>&1) || rc=$?
  if { [ "$soll" = 0 ] && [ "$rc" -eq 0 ]; } || { [ "$soll" = rot ] && [ "$rc" -ne 0 ]; }; then
    if [ -z "$muster" ] || grep -qF -- "$muster" "$platz/ci.out"; then ok "$name (Exit $rc)"; return; fi
  fi
  fehl "$name: Exit $rc, erwartet ${soll}${muster:+ mit '$muster'} ($(tail -c 200 "$platz/ci.out" | tr '\n' ' '))"
}
# C1 Pruefsumme (ohne Scanner): richtig, falsch, Datei fehlt.
printf 'probe\n' > "$platz/binaer"
soll_sha=$( (command -v sha256sum >/dev/null && sha256sum "$platz/binaer" || shasum -a 256 "$platz/binaer") | cut -d' ' -f1)
lauf_ci 'C1 Pruefsumme richtig' 0 'Pruefsumme ok' "$platz" pruefsumme "$platz/binaer" "$soll_sha"
lauf_ci 'C1 Pruefsumme falsch' rot 'Pruefsumme weicht ab' "$platz" pruefsumme "$platz/binaer" "$(printf '%064d' 0)"
lauf_ci 'C1 Datei fehlt' rot 'fehlt' "$platz" pruefsumme "$platz/gibt-es-nicht" "$soll_sha"
# C2–C4 Verdrahtung: keine gitleaks-action, Workflow = Vorlage + Job, Schritte rufen das Skript.
if grep -qE 'uses:[[:space:]]*gitleaks/' "$CI_VORLAGE" "$CI_WORKFLOW"; then fehl 'C2 gitleaks-action eingebunden (EULA)'
else ok 'C2 keine gitleaks-action'; fi
groesse=$(wc -c < "$CI_VORLAGE" | tr -d ' ')
# head -c statt cmp -n: BSD-cmp (macOS) meldet mit -n bei ungleicher Dateilaenge Abweichung.
if [ -f "$CI_WORKFLOW" ] && head -c "$groesse" "$CI_WORKFLOW" | cmp -s - "$CI_VORLAGE"; then ok 'C3 secret-scan.yml beginnt byte-gleich mit der Vorlage'
else fehl 'C3 secret-scan.yml weicht von hooks/ci-secret-scan.yml.vorlage ab'; fi
fehlt_schritt=""
for zeile in '          bash hooks/ci-secret-scan.sh pruefsumme "$ziel/gitleaks.tar.gz" "$GITLEAKS_SHA256"' \
             '          bash hooks/ci-secret-scan.sh kanarie .gitleaks.toml' \
             '          bash hooks/ci-secret-scan.sh selbsttest .gitleaks.toml' \
             '        run: bash hooks/ci-secret-scan.sh scan .gitleaks.toml "$EREIGNIS" "$PR_BASIS" "$PR_KOPF" "$PUSH_VORHER" "$PUSH_NACHHER"'; do
  grep -qxF -- "$zeile" "$CI_VORLAGE" || fehlt_schritt="$fehlt_schritt [${zeile##*ci-secret-scan.sh }]"
done
if [ -z "$fehlt_schritt" ] && grep -qE '^      GITLEAKS_SHA256: "[0-9a-f]{64}"$' "$CI_VORLAGE"; then
  ok 'C4 Vorlage ruft pruefsumme, kanarie, selbsttest und scan auf (SHA-256 fest)'
else fehl "C4 Vorlage: Schritt fehlt oder SHA-256 nicht fest:$fehlt_schritt"; fi
if braucht_scanner 'C5–C10 CI-Skript mit Scanner'; then
  # C5 Kanarienprobe: Repo-Konfiguration erkennt, leere und abgeschaltete nicht.
  : > "$platz/leer.toml"
  printf '[extend]\nuseDefault = false\n' > "$platz/aus.toml"
  lauf_ci 'C5 Kanarie mit .gitleaks.toml' 0 'Kanarienprobe ok' "$platz" kanarie "$TOML_REPO"
  lauf_ci 'C5 Kanarie leere Konfiguration' rot 'fehlt oder ist leer' "$platz" kanarie "$platz/leer.toml"
  lauf_ci 'C5 Kanarie Standardregeln aus: Positivliste' rot 'ausserhalb der Positivliste' "$platz" kanarie "$platz/aus.toml"
  PATH="$platz/attrappe:$PATH" lauf_ci 'C5 Kanarie wirkungsloser Scanner' rot 'Kanarienprobe nicht erkannt' "$platz" kanarie "$TOML_REPO"
  # C12 Folge #28 R1/N1: Standard-ID mit path und der N1-Gegenfall scheitern schon an der Positivliste.
  for r in gitlab-pat github-pat; do
    entwertet "$TOML_REPO" "$r" > "$platz/entwertet-$r.toml"
    lauf_ci "C12 Standard-ID $r mit path: Positivliste" rot 'Praefix geschuetzter-pfad-' "$platz" kanarie "$platz/entwertet-$r.toml"
  done
  n1_gegenfall > "$platz/n1.toml"
  lauf_ci 'C12 Gegenfall N1: Positivliste' rot 'ausserhalb der Positivliste' "$platz" kanarie "$platz/n1.toml"
  # C6 Selbsttest: getrennte Nachweise je Datei und Regel-ID (B4). Mit abgeschalteten
  # Standardregeln findet die Pfadregel .env weiter, der Token fehlt -> rot.
  { printf '[extend]\nuseDefault = false\n'; sed -n '/^# Muster:/,$p' "$TOML_REPO"; } > "$platz/nur-pfade.toml"
  printf '[extend]\nuseDefault = true\n' > "$platz/nur-inhalt.toml"
  lauf_ci 'C6 Selbsttest mit .gitleaks.toml' 0 'Selbsttest ok' "$platz" selbsttest "$TOML_REPO"
  lauf_ci 'C6 Selbsttest ohne Inhaltsregeln' rot 'Token nicht von der Inhaltsregel' "$platz" selbsttest "$platz/nur-pfade.toml"
  lauf_ci 'C6 Selbsttest ohne Pfadregeln' rot '.env nicht von einer Pfadregel' "$platz" selbsttest "$platz/nur-inhalt.toml"
  # C7 Scan in echten Fixture-Repos.
  S="$platz/scan"; iso git init -q --template= "$S" && cp "$TOML_REPO" "$S/.gitleaks.toml"
  printf 'a\n' > "$S/a.md"; iso git -C "$S" add a.md .gitleaks.toml; iso git -C "$S" commit -q -m start
  basis=$(iso git -C "$S" rev-parse HEAD)
  printf 'b\n' > "$S/b.md"; iso git -C "$S" add b.md; iso git -C "$S" commit -q -m sauber
  sauber=$(iso git -C "$S" rev-parse HEAD)
  lauf_ci 'C7 Bereich sauber' 0 'Scan ok: 1 von 1' "$S" scan .gitleaks.toml pull_request "$basis" "$sauber" "" ""
  lauf_ci 'C7 Kopf fehlt (B1)' rot 'Kopf-Revision' "$S" scan .gitleaks.toml pull_request "$basis" "$(printf '%040d' 1)" "" ""
  lauf_ci 'C7 Basis fehlt, Historie sauber: Vollscan' 0 'scanne die ganze Historie' "$S" scan .gitleaks.toml pull_request "$(printf '%040d' 2)" "$sauber" "" ""
  printf 'token = "%s" # ERFUNDEN\n' "$(erfunden)" > "$S/t.txt"; iso git -C "$S" add t.txt; iso git -C "$S" commit -q -m token
  printf 'c\n' > "$S/c.md"; iso git -C "$S" add c.md; iso git -C "$S" commit -q -m danach
  spaet=$(iso git -C "$S" rev-parse HEAD)
  lauf_ci 'C7 Token im Bereich' rot 'meldet Funde' "$S" scan .gitleaks.toml pull_request "$sauber" "$spaet" "" ""
  lauf_ci 'C7 Basis fehlt (Force-Push), Token frueher in der Historie' rot 'meldet Funde' "$S" scan .gitleaks.toml push "" "" "$(printf '%040d' 3)" "$spaet"
  # B3: Beide Eltern sauber, erst die Merge-Aufloesung bringt den Token.
  M="$platz/merge"; iso git init -q --template= "$M" && cp "$TOML_REPO" "$M/.gitleaks.toml"
  printf 'a\n' > "$M/a.md"; iso git -C "$M" add a.md .gitleaks.toml; iso git -C "$M" commit -q -m start
  mbasis=$(iso git -C "$M" rev-parse HEAD); mzweig=$(iso git -C "$M" symbolic-ref --short HEAD)
  iso git -C "$M" checkout -q -b seite; printf 's\n' > "$M/s.md"; iso git -C "$M" add s.md; iso git -C "$M" commit -q -m seite
  iso git -C "$M" checkout -q "$mzweig"; printf 'h\n' > "$M/h.md"; iso git -C "$M" add h.md; iso git -C "$M" commit -q -m haupt
  iso git -C "$M" merge -q --no-commit seite >/dev/null 2>&1
  printf 'token = "%s" # ERFUNDEN\n' "$(erfunden)" > "$M/boese.txt"; iso git -C "$M" add boese.txt; iso git -C "$M" commit -q --no-verify -m merge
  mkopf=$(iso git -C "$M" rev-parse HEAD)
  lauf_ci 'C7 Token nur im Merge-Ergebnis (B3)' rot 'meldet Funde' "$M" scan .gitleaks.toml pull_request "$mbasis" "$mkopf" "" ""
  # Zaehlpruefung: Ein Scanner, der Merge-Commits nicht mitzaehlt (hier: -m gestrichen),
  # sieht weniger Commits als der Bereich hat -> rot, auch ohne Fund.
  iso git -C "$M" reset -q --hard HEAD~1; iso git -C "$M" merge -q --no-edit seite >/dev/null 2>&1
  mkopf2=$(iso git -C "$M" rev-parse HEAD)
  echt=$(command -v gitleaks); mkdir -p "$platz/shim"
  printf '#!/bin/bash\nargs=()\nfor a in "$@"; do case "$a" in --log-opts=-m\\ *) a="--log-opts=${a#--log-opts=-m }";; esac; args+=("$a"); done\nexec %s "${args[@]}"\n' "$echt" > "$platz/shim/gitleaks"
  chmod +x "$platz/shim/gitleaks"
  rc=0; (cd "$M" && PATH="$platz/shim:$PATH" bash "$CI_SKRIPT" scan .gitleaks.toml pull_request "$mbasis" "$mkopf2" "" "" </dev/null >"$platz/ci.out" 2>&1) || rc=$?
  if [ "$rc" -ne 0 ] && grep -qF 'Pruefung unvollstaendig' "$platz/ci.out"; then ok "C7 Scanner zaehlt Merge nicht mit: rot (Exit $rc)"
  else fehl "C7 Zaehlpruefung: Exit $rc, erwartet rot mit 'Pruefung unvollstaendig'"; fi
  lauf_ci 'C7 sauberer Merge mit echtem Scanner' 0 'Scan ok: 3 von 3' "$M" scan .gitleaks.toml pull_request "$mbasis" "$mkopf2" "" ""
  # C8 flacher Klon (#28 Fixrunde 2, B1): A -> B (Token) -> C (entfernt) -> D. Im Klon mit
  # Tiefe 1 fehlen A bis C; rev-list und Scanner saehen nur D und waeren sich einig.
  H="$platz/historie"; iso git init -q --template= "$H" && cp "$TOML_REPO" "$H/.gitleaks.toml"
  printf 'a\n' > "$H/a.md"; iso git -C "$H" add a.md .gitleaks.toml; iso git -C "$H" commit -q -m A
  ha=$(iso git -C "$H" rev-parse HEAD)
  printf 'token = "%s" # ERFUNDEN\n' "$(erfunden)" > "$H/t.txt"; iso git -C "$H" add t.txt; iso git -C "$H" commit -q -m B
  iso git -C "$H" rm -q t.txt; iso git -C "$H" commit -q -m C
  printf 'd\n' > "$H/d.md"; iso git -C "$H" add d.md; iso git -C "$H" commit -q -m D
  hd=$(iso git -C "$H" rev-parse HEAD)
  lauf_ci 'C8 Gegenprobe vollstaendiger Klon: Token in B gefunden' rot 'meldet Funde' "$H" scan .gitleaks.toml pull_request "$ha" "$hd" "" ""
  if iso git clone -q --depth 1 "file://$H" "$platz/historie-flach" 2>/dev/null; then
    lauf_ci 'C8 flacher Klon (Tiefe 1): Abbruch statt gruen' rot 'flacher Klon' "$platz/historie-flach" scan .gitleaks.toml pull_request "$ha" "$hd" "" ""
  else fehl 'C8 Fixture: flacher Klon nicht herstellbar'; fi
  # C8b/C8c Grafts und Replace-Refs (#28 Fixrunde 3, B1): D wird zur Wurzel, der Klon ist nicht
  # flach; rev-list und Scanner saehen nur D.
  iso git clone -q "file://$H" "$platz/historie-graft" 2>/dev/null || fehl 'C8b Fixture: Klon nicht herstellbar'
  mkdir -p "$(iso git -C "$platz/historie-graft" rev-parse --absolute-git-dir)/info"
  printf '%s\n' "$hd" > "$(iso git -C "$platz/historie-graft" rev-parse --absolute-git-dir)/info/grafts"
  lauf_ci 'C8b Graft macht D zur Wurzel: Abbruch statt gruen' rot 'Grafts vorhanden' "$platz/historie-graft" scan .gitleaks.toml pull_request "$ha" "$hd" "" ""
  iso git clone -q "file://$H" "$platz/historie-replace" 2>/dev/null || fehl 'C8c Fixture: Klon nicht herstellbar'
  iso git -C "$platz/historie-replace" replace --graft "$hd" || fehl 'C8c Fixture: replace --graft gescheitert'
  lauf_ci 'C8c Replace-Ref macht D zur Wurzel: Abbruch statt gruen' rot 'Replace-Refs vorhanden' "$platz/historie-replace" scan .gitleaks.toml pull_request "$ha" "$hd" "" ""
  # C9 Pfad-Ausnahmen (#28 Fixrunde 2, B2): global und je Regel, Kanarie und Scan.
  P="$platz/ausnahme"; iso git init -q --template= "$P"
  { cat "$TOML_REPO"; printf "\n[[allowlists]]\npaths = ['''^src/''']\n"; } > "$P/.gitleaks.toml"
  { cat "$TOML_REPO"; printf "\n[[rules]]\nid = \"github-pat\"\n[[rules.allowlists]]\npaths = ['''^src/''']\n"; } > "$platz/regel-ausnahme.toml"
  printf 'a\n' > "$P/a.md"; iso git -C "$P" add a.md .gitleaks.toml; iso git -C "$P" commit -q -m start
  pbasis=$(iso git -C "$P" rev-parse HEAD)
  mkdir -p "$P/src"; printf 'token = "%s" # ERFUNDEN\n' "$(erfunden)" > "$P/src/app.ts"
  iso git -C "$P" add src/app.ts; iso git -C "$P" commit -q -m token
  pkopf=$(iso git -C "$P" rev-parse HEAD)
  lauf_ci 'C9 Scan mit globaler Pfad-Ausnahme, Token in src/app.ts: blockiert' rot 'ausserhalb der Positivliste' "$P" scan .gitleaks.toml pull_request "$pbasis" "$pkopf" "" ""
  lauf_ci 'C9 Kanarie mit globaler Pfad-Ausnahme: blockiert' rot 'ausserhalb der Positivliste' "$platz" kanarie "$P/.gitleaks.toml"
  lauf_ci 'C9 Kanarie mit Pfad-Ausnahme je Regel: blockiert' rot 'ausserhalb der Positivliste' "$platz" kanarie "$platz/regel-ausnahme.toml"
  # C11 die sieben Codex-Gegenfaelle in der CI (Positivliste mit TOML-Parser); die Vorlage geht durch.
  mkdir -p "$platz/faelle-ci"; faelle_bauen "$platz/faelle-ci"
  for i in 1 2 3 4 5 6 7; do
    lauf_ci "C11 Gegenfall $i ${FAELLE_NAMEN[$((i-1))]}: blockiert" rot 'ausserhalb der Positivliste' "$platz" kanarie "$platz/faelle-ci/fall$i.toml"
  done
  lauf_ci 'C11 gitleaks.toml.vorlage in der Positivliste' 0 'Kanarienprobe ok' "$platz" kanarie "$TOML_VORLAGE"
  # C10 dokumentiert die Grenze (hooks/README.md, "Gruen heisst geprueft"): Die eingebaute
  # Standardkonfiguration nimmt u. a. package-lock.json aus; die Ausnahmen-Pruefung sieht das
  # nicht. Wird dieser Fall rot, hat gitleaks die Liste geaendert: Doku anpassen.
  L="$platz/lock"; iso git init -q --template= "$L" && cp "$TOML_REPO" "$L/.gitleaks.toml"
  printf 'a\n' > "$L/a.md"; iso git -C "$L" add a.md .gitleaks.toml; iso git -C "$L" commit -q -m start
  lbasis=$(iso git -C "$L" rev-parse HEAD)
  printf '{"token": "%s"}\n' "$(erfunden)" > "$L/package-lock.json"; iso git -C "$L" add package-lock.json; iso git -C "$L" commit -q -m lock
  lkopf=$(iso git -C "$L" rev-parse HEAD)
  lauf_ci 'C10 Grenze: Token in package-lock.json bleibt unentdeckt (Standard-Ausnahme von gitleaks)' 0 'Scan ok' "$L" scan .gitleaks.toml pull_request "$lbasis" "$lkopf" "" ""
fi

# --- Teil N: flacher Klon (N-1) -------------------------------------------------------
if iso git -C "$repo" rev-parse --verify -q HEAD >/dev/null 2>&1; then
  F="$platz/flach"
  if iso git clone -q --depth 1 "file://$repo" "$F" 2>/dev/null; then
    mkdir -p "$F/hooks/tests" && cp "$ROTBEWEIS" "$F/hooks/tests/rot-beweis.sh" && cp "$VERGLEICH" "$F/hooks/tests/test-verhaltensvergleich.py"
    # Stub-Suite, die sofort scheitert: Ohne die Historienpruefung bricht der Rot-Beweis dann
    # in Sekunden an seiner Vorbedingung ab (andere Meldung), statt alle Mutanten zu laufen.
    printf '#!/bin/sh\nexit 1\n' > "$F/hooks/tests/test-guard.sh" && chmod +x "$F/hooks/tests/test-guard.sh"
    (cd "$F" && iso bash hooks/tests/rot-beweis.sh </dev/null >"$platz/flach.out" 2>&1); rc=$?
    if [ "$rc" -ne 0 ] && grep -qF 'braucht die Git-Historie bis e983bd6' "$platz/flach.out"; then ok 'N-1 Rot-Beweis im flachen Klon: klarer Abbruch'
    else fehl "N-1 Rot-Beweis im flachen Klon: Exit $rc, Meldung fehlt ($(head -c 200 "$platz/flach.out" | tr '\n' ' '))"; fi
    (cd "$F" && iso python3 hooks/tests/test-verhaltensvergleich.py </dev/null >"$platz/flach2.out" 2>&1); rc=$?
    if [ "$rc" -ne 0 ] && grep -qF 'braucht die Git-Historie bis e983bd6' "$platz/flach2.out" && ! grep -q Traceback "$platz/flach2.out"; then
      ok 'N-1 Verhaltensvergleich im flachen Klon: klarer Abbruch ohne Traceback'
    else fehl "N-1 Verhaltensvergleich im flachen Klon: Exit $rc ($(tail -c 200 "$platz/flach2.out" | tr '\n' ' '))"; fi
  else fehl 'N-1 Fixture: flacher Klon nicht herstellbar'; fi
else echo 'uebersprungen: N-1 (kein Git-Repo, z. B. Export)'; fi

echo "Werkzeug-Tests: $fehl Fehler"
[ "$fehl" -eq 0 ]
