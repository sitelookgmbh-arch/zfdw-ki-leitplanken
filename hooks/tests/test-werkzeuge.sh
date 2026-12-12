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
# ersetzbar: WZ_PRECOMMIT, WZ_TOML_VORLAGE, WZ_TOML_REPO, WZ_CI_VORLAGE, WZ_CI_WORKFLOW,
# WZ_ROTBEWEIS, WZ_VERGLEICH, GUARD.
#
# Aufruf:  hooks/tests/test-werkzeuge.sh

set -uo pipefail
hier=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$hier/../.." && pwd)
GUARD="${GUARD:-$repo/hooks/guard-geschuetzte-daten.sh}"
PRECOMMIT="${WZ_PRECOMMIT:-$repo/hooks/pre-commit.vorlage}"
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
#   PFAD_ART: ohne (PATH ohne gitleaks) | mit (normaler PATH)
commit_probe() {
  local name="$1" soll="$2" muster="$3" pfad_art="$4" vorher nachher rc pfad="$PATH"
  shift 4
  [ "$pfad_art" = ohne ] && pfad="/usr/bin:/bin"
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

# --- Teil C: CI-Vorlage -------------------------------------------------------------
if grep -qE '^      GITLEAKS_SHA256: "[0-9a-f]{64}"$' "$CI_VORLAGE" && grep -qF 'sha256sum -c -' "$CI_VORLAGE"; then
  ok 'C1 CI-Vorlage: SHA-256 fest eingetragen und geprueft'
else fehl 'C1 CI-Vorlage: SHA-256 fehlt oder wird nicht geprueft'; fi
if grep -qE 'uses:[[:space:]]*gitleaks/' "$CI_VORLAGE" "$CI_WORKFLOW"; then fehl 'C2 gitleaks-action eingebunden (EULA)'
else ok 'C2 keine gitleaks-action'; fi
groesse=$(wc -c < "$CI_VORLAGE" | tr -d ' ')
# head -c statt cmp -n: BSD-cmp (macOS) meldet mit -n bei ungleicher Dateilaenge Abweichung.
if [ -f "$CI_WORKFLOW" ] && head -c "$groesse" "$CI_WORKFLOW" | cmp -s - "$CI_VORLAGE"; then ok 'C3 secret-scan.yml beginnt byte-gleich mit der Vorlage'
else fehl 'C3 secret-scan.yml weicht von hooks/ci-secret-scan.yml.vorlage ab'; fi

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
