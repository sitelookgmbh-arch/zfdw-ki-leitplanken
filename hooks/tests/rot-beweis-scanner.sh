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
  if ! awk "$programm" "$quelle" > "$datei" 2>"$datei.err"; then
    printf '  ????  %-48s awk endet mit Fehler — Mutante pruefen: %s\n' "$name" "$(head -n 1 "$datei.err")"; blind=$((blind+1)); return
  fi
  if [ ! -s "$datei" ]; then
    printf '  ????  %-48s Mutation liefert eine leere Datei — Mutante pruefen\n' "$name"; blind=$((blind+1)); return
  fi
  if cmp -s "$datei" "$quelle"; then
    printf '  ????  %-48s Mutation hat nichts geaendert — Mutante pruefen\n' "$name"; blind=$((blind+1)); return
  fi
  # Eine Shell-Mutante mit Syntaxfehler liesse die Suite aus dem falschen Grund rot enden (#29 N2):
  # das ist ein Fehler der Mutante, kein Nachweis. Erkannt am Shebang der Quelle.
  if head -n 1 "$quelle" | grep -qE '^#!.*[/ ](ba)?sh( |$)' && ! bash -n "$datei" 2>"$datei.err"; then
    printf '  ????  %-48s Mutante ist kein gueltiges bash — Mutante pruefen: %s\n' "$name" "$(head -n 1 "$datei.err")"; blind=$((blind+1)); return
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
mutante "pre-commit: Kanarienprobe entfernt" WZ_PRECOMMIT hooks/pre-commit.vorlage \
  '{sub(/^if ! kanarie; then$/, "if false; then")} {print}' 'W8'
mutante "pre-commit: fehlende Konfiguration erlaubt" WZ_PRECOMMIT hooks/pre-commit.vorlage \
  '{sub(/^if \[ -s "\$wurzel\/\.gitleaks\.toml" \]; then$/, "if true; then")} {print}' 'W10'
mutante "pre-merge-commit: ruft pre-commit nicht auf" WZ_PREMERGE hooks/pre-merge-commit.vorlage \
  '{sub(/^exec "\$hook"$/, "exit 0")} {print}' 'W11 automatischer Merge'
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
mutante "CI-Vorlage: Pruefsumme nicht aufgerufen" WZ_CI_VORLAGE hooks/ci-secret-scan.yml.vorlage \
  '/ci-secret-scan.sh pruefsumme/{next} {print}' 'C4'
mutante "CI-Vorlage: Selbsttest-Schritt entfernt" WZ_CI_VORLAGE hooks/ci-secret-scan.yml.vorlage \
  '/ci-secret-scan.sh selbsttest/{next} {print}' 'C4'
# Schicht 3: die Logik in hooks/ci-secret-scan.sh (#28 B1/B3/B4/B5), ausgefuehrt in C1/C5–C7
mutante "CI-Skript: Pruefsumme nur als Kommentar" WZ_CI_SKRIPT hooks/ci-secret-scan.sh \
  '/\[ "\$ist" = "\$2" \] \|\| fehler/{print "  : # " $0; next} {print}' 'C1 Pruefsumme falsch'
mutante "CI-Skript: Kanarie wirkungslos" WZ_CI_SKRIPT hooks/ci-secret-scan.sh \
  '/\[ "\$rc" -eq 1 \] \|\| fehler "Kanarienprobe nicht erkannt/{print "  :"; next} {print}' 'C5 Kanarie wirkungsloser Scanner'
mutante "CI-Skript: Selbsttest entfernt" WZ_CI_SKRIPT hooks/ci-secret-scan.sh \
  '{print} /^selbsttest\(\) \{/{print "  echo \"Selbsttest ok\"; return 0"}' 'C6 Selbsttest ohne Inhaltsregeln'
mutante "CI-Skript: Hauptscan wirkungslos" WZ_CI_SKRIPT hooks/ci-secret-scan.sh \
  '/gitleaks git --no-banner --redact --config "\$konfig"/{print "  : 2>\"$log\""; next} {print}' 'C7 Token im Bereich'
mutante "CI-Skript: Scanner-Exit ignoriert" WZ_CI_SKRIPT hooks/ci-secret-scan.sh \
  '/gitleaks git --no-banner --redact --config "\$konfig"/{sub(/\|\| rc=\$\?/, "|| true")} {print}' 'C7 Token im Bereich'
mutante "CI-Skript: Kopf-Revision nicht geprueft" WZ_CI_SKRIPT hooks/ci-secret-scan.sh \
  '/\[ -n "\$bis" \] && git rev-parse --verify/{print "  true \\"; next} {print}' 'C7 Kopf fehlt'
mutante "CI-Skript: fehlende Basis leer gescannt" WZ_CI_SKRIPT hooks/ci-secret-scan.sh \
  '/^    von=""$/{print "    :"; next} {print}' 'C7 Basis fehlt, Historie sauber'
mutante "CI-Skript: Merge ohne Diff" WZ_CI_SKRIPT hooks/ci-secret-scan.sh \
  '{sub(/"--log-opts=-m \$bereich"/, "\"--log-opts=$bereich\"")} {print}' 'C7 Token nur im Merge-Ergebnis'
mutante "CI-Skript: Zaehlpruefung entfernt" WZ_CI_SKRIPT hooks/ci-secret-scan.sh \
  '/\[ "\$gescannt" = "\$erwartet" \]/{print "  true \\"; next} {print}' 'C7 Zaehlpruefung'
# #28 Fixrunde 2: flacher Klon (B1) und Pfad-Ausnahmen (B2).
mutante "CI-Skript: Flach-Pruefung entfernt" WZ_CI_SKRIPT hooks/ci-secret-scan.sh \
  '/\[ "\$\(git rev-parse --is-shallow-repository\)" = false \]/{print "  true \\"; next} {print}' 'C8 flacher Klon'
# #28 Fixrunde 3: Positivliste (B2) und Grafts/Replace-Refs (B1).
mutante "CI-Skript: Positivliste entfernt" WZ_CI_SKRIPT hooks/ci-secret-scan.sh \
  '/treffer=\$\("\$py" -I -c "\$POSITIVLISTE_PY" "\$1" 2>&1\) \|\| fehler/{print "  treffer=; true || fehler \"x"; next} {print}' 'C11 Gegenfall 1'
mutante "pre-commit: Positivliste entfernt" WZ_PRECOMMIT hooks/pre-commit.vorlage \
  '{sub(/treffer=\$\("\$py" -I -c "\$POSITIVLISTE_PY" "\$\{konfig\[1\]\}" 2>&1\) \|\| true/, "treffer=")} {print}' 'W14 Parser, Gegenfall 1'
mutante "pre-commit: Textsperre entfernt" WZ_PRECOMMIT hooks/pre-commit.vorlage \
  '{sub(/treffer=\$\(textsperre "\$\{konfig\[1\]\}"\)/, "treffer=")} {print}' 'W15 Textsperre, Gegenfall 1'
# Folge #28: ID-Praefix (R1) in beiden Parsern und in der Textsperre; Textsperre als Positivliste (N1).
mutante "CI-Skript: ID-Praefix nicht geprueft" WZ_CI_SKRIPT hooks/ci-secret-scan.sh \
  '/elif isinstance\(r\["id"\], str\) and not re\.fullmatch/{getline; next} {print}' 'C12 Standard-ID gitlab-pat'
mutante "pre-commit: Parser ohne ID-Praefix" WZ_PRECOMMIT hooks/pre-commit.vorlage \
  '/elif isinstance\(r\["id"\], str\) and not re\.fullmatch/{getline; next} {print}' 'W17 Parser, Standard-ID gitlab-pat'
mutante "pre-commit: Textsperre ohne ID-Praefix" WZ_PRECOMMIT hooks/pre-commit.vorlage \
  '/if \(hat_id\+\+\) melde/{sub(/geschuetzter-pfad-/, "")} {print}' 'W17 Textsperre, Standard-ID gitlab-pat'
mutante "pre-commit: Textsperre ohne [extend]-Pflicht" WZ_PRECOMMIT hooks/pre-commit.vorlage \
  '{sub(/if \(!ext \|\| !use\) print/, "if (0) print")} {print}' 'W18 Textsperre, ohne [extend]'
mutante "pre-commit: Textsperre laesst Unbekanntes durch" WZ_PRECOMMIT hooks/pre-commit.vorlage \
  '/^    \{ melde\("nicht in der Positivliste \(" schluessel "\)"\) \}$/{print "    { next }"; next} {print}' 'W18 Textsperre, regex in eigener Regel'
mutante "CI-Skript: Graft-Pruefung entfernt" WZ_CI_SKRIPT hooks/ci-secret-scan.sh \
  '/\[ ! -e "\$\(git rev-parse --git-path info\/grafts\)" \]/{print "  true \\"; next} {print}' 'C8b'
mutante "CI-Skript: Replace-Pruefung entfernt" WZ_CI_SKRIPT hooks/ci-secret-scan.sh \
  '/\[ -z "\$\(git replace -l\)" \]/{print "  true \\"; next} {print}' 'C8c'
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
