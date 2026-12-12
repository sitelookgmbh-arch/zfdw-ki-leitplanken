#!/usr/bin/env bash
# Rot-Beweis fuer die Schichten 2 und 3 (pre-commit.vorlage, gitleaks-Konfigurationen,
# CI-Vorlage) und fuer den Abbruch im flachen Klon (N-1).
#
# Wie hooks/tests/rot-beweis.sh: Jede Mutante ist ein Rueckfall auf einen Fehler, den die
# Vorlagen haben koennten. hooks/tests/test-werkzeuge.sh muss bei jeder rot werden, und
# zwar in genau dem zugehoerigen Fall (Muster). Braucht gitleaks (SCANNER_PFLICHT=1).
#
# Getrennt vom Rot-Beweis des Guards: Dessen Zahl steht auf wirkarchitektur.de und wird
# dort gegen einen Lauf ohne gitleaks geprueft.
#
# Aufruf:  hooks/tests/rot-beweis-scanner.sh

set -uo pipefail
hier="$(cd "$(dirname "$0")" && pwd)"
repo="$(cd "$hier/../.." && pwd)"
tests="$hier/test-werkzeuge.sh"
werkstatt=$(mktemp -d)
trap 'rm -rf "$werkstatt"' EXIT
erkannt=0; blind=0
export SCANNER_PFLICHT=1

if ! "$tests" </dev/null >/dev/null 2>&1; then
  echo "Abbruch: test-werkzeuge.sh ist schon gegen die unveraenderten Vorlagen rot (oder gitleaks fehlt)."
  exit 1
fi

# mutante NAME VARIABLE QUELLE AWK MUSTER — QUELLE mutieren, per VARIABLE (WZ_…) einsetzen.
mutante() {
  local name="$1" var="$2" quelle="$repo/$3" programm="$4" muster="$5" datei ausgabe
  datei="$werkstatt/$(printf '%s' "$name" | tr -c 'a-zA-Z0-9' '_')_${3##*/}"
  awk "$programm" "$quelle" > "$datei"
  if cmp -s "$datei" "$quelle"; then
    printf '  ????  %-48s Mutation hat nichts geaendert — Mutante pruefen\n' "$name"; blind=$((blind+1)); return
  fi
  chmod +x "$datei"
  if ausgabe=$(env "$var=$datei" "$tests" </dev/null 2>&1); then
    printf '  BLIND %-48s Tests bleiben gruen\n' "$name"; blind=$((blind+1))
  elif ! printf '%s\n' "$ausgabe" | grep -E '^FEHL ' | grep -qF -- "$muster"; then
    printf '  BLIND %-48s rot, aber nicht im Fall: %s\n' "$name" "$muster"; blind=$((blind+1))
  else
    printf '  rot   %-48s erkannt\n' "$name"; erkannt=$((erkannt+1))
  fi
}

echo "Mutanten gegen test-werkzeuge.sh:"
# Schicht 2: pre-commit.vorlage
mutante "pre-commit: ohne gitleaks offen" WZ_PRECOMMIT hooks/pre-commit.vorlage \
  '/Bewusst ohne Scanner: LEITPLANKEN_SCANNER=optional/{f=1} f && /^  exit 1$/{sub(/exit 1/,"exit 0"); f=0} {print}' 'W1'
mutante "pre-commit: Scanner nicht aufgerufen" WZ_PRECOMMIT hooks/pre-commit.vorlage \
  '{sub(/^if ! scanner_staged; then$/, "if false; then")} {print}' 'W3'
mutante "pre-commit: Guard nicht aufgerufen" WZ_PRECOMMIT hooks/pre-commit.vorlage \
  '/^"\$guard" --staged \|\| exit \$\?$/{print ":"; next} {print}' 'W5'
mutante "pre-commit: jeder Wert lockert" WZ_PRECOMMIT hooks/pre-commit.vorlage \
  '{sub(/\[ "\$\{LEITPLANKEN_SCANNER:-\}" = optional \]/, "[ -n \"${LEITPLANKEN_SCANNER:-}\" ]")} {print}' 'W6'
# Konfiguration: Pfadregeln und Standardregeln
mutante "Vorlage: Regel .env.* fehlt" WZ_TOML_VORLAGE hooks/gitleaks.toml.vorlage \
  '/^# Muster: \.env\.\*$/{s=5} s>0{s--; next} {print}' 'A1'
mutante "Vorlage: id_rsa nur oben im Repo" WZ_TOML_VORLAGE hooks/gitleaks.toml.vorlage \
  '{sub(/\^id_rsa\|\(\^\|\/\)id_rsa\[\^\/\]\*\$/, "^id_rsa")} {print}' 'A1'
mutante "Vorlage: Standardregeln aus" WZ_TOML_VORLAGE hooks/gitleaks.toml.vorlage \
  '{sub(/^useDefault = true$/, "useDefault = false")} {print}' 'W3'
mutante "Repo: Regel seed/real/* fehlt" WZ_TOML_REPO .gitleaks.toml \
  '/^# Muster: seed\/real\/\*$/{s=5} s>0{s--; next} {print}' 'A2'
# Schicht 3: CI-Vorlage und Workflow
mutante "CI-Vorlage: Pruefsumme nicht geprueft" WZ_CI_VORLAGE hooks/ci-secret-scan.yml.vorlage \
  '/sha256sum -c -/{next} {print}' 'C1'
mutante "Workflow weicht von der Vorlage ab" WZ_CI_WORKFLOW .github/workflows/secret-scan.yml \
  '!d && /^    timeout-minutes: 10$/{sub(/10/,"30"); d=1} {print}' 'C3'
mutante "Workflow nutzt gitleaks-action" WZ_CI_WORKFLOW .github/workflows/secret-scan.yml \
  '{print} END{print "      - uses: gitleaks/gitleaks-action@v2"}' 'C2'
# N-1: verstaendlicher Abbruch im flachen Klon
mutante "Rot-Beweis ohne Historienpruefung" WZ_ROTBEWEIS hooks/tests/rot-beweis.sh \
  '/^if ! git -C "\$hier" cat-file -e/{s=1} s && /^fi$/{s=0; next} s{next} {print}' 'N-1 Rot-Beweis'
mutante "Vergleich ohne Historienpruefung" WZ_VERGLEICH hooks/tests/test-verhaltensvergleich.py \
  '/^if subprocess.run\(\[.git., .cat-file./{s=1} s && /fetch-depth: 0\)\./{s=0; next} s{next} {print}' 'N-1 Verhaltensvergleich'

echo
echo "$erkannt erkannt, $blind blind"
[ "$blind" -eq 0 ]
