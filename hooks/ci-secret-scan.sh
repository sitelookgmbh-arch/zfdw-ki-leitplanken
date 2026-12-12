#!/usr/bin/env bash
# Schicht 3 (hooks/README.md, "Drei Schichten"): die Logik des CI-Secret-Scans als Skript,
# damit sie lokal gegen Fixtures laeuft und Mutanten sie treffen koennen. Der Workflow
# (hooks/ci-secret-scan.yml.vorlage) ruft nur diese Unterbefehle auf.
#
#   pruefsumme DATEI SHA256      Binary gegen den fest eingetragenen SHA-256 pruefen
#   kanarie KONFIG               Konfiguration ohne Pfad-Ausnahmen (paths in einer Allowlist,
#                                [extend] path), und ein zur Laufzeit erfundener Token ueber
#                                stdin MUSS mit ihr erkannt werden (faengt leere Konfiguration,
#                                abgeschaltete Standardregeln, defekten Scanner)
#   selbsttest KONFIG            Temp-Repo mit erfundenem Token und .env: beide muessen
#                                gefunden werden, geprueft ueber Datei und Regel-ID
#   scan KONFIG EREIGNIS BASIS KOPF VORHER NACHHER
#                                neue Commits scannen, Merge-Diffs eingeschlossen (-m);
#                                flacher Klon, fehlende Kopf-Revision, Pfad-Ausnahmen und zu
#                                wenig gescannte Commits sperren
#
# Rueckgabe: 0 = in Ordnung; 1 = Fund oder Pruefung gescheitert; 2 = falscher Aufruf.
# Kein Geheimnis liegt im Repo: Token entstehen zur Laufzeit und landen nirgends.

set -euo pipefail

fehler() { echo "BLOCKIERT — secret-scan: $*" >&2; exit 1; }
erfunden() { printf 'ghp_%s' "$(od -An -N18 -tx1 /dev/urandom | tr -d ' \n')"; }
sha256() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | cut -d' ' -f1
  else shasum -a 256 "$1" | cut -d' ' -f1; fi
}

pruefsumme() { # DATEI SOLL
  [ -f "$1" ] || fehler "Pruefsumme: $1 fehlt"
  [[ "$2" =~ ^[0-9a-f]{64}$ ]] || fehler "Pruefsumme: Sollwert ist kein SHA-256"
  local ist; ist=$(sha256 "$1")
  [ "$ist" = "$2" ] || fehler "Pruefsumme weicht ab (ist $ist, soll $2) — Download nicht verwenden"
  echo "Pruefsumme ok: $2"
}

# Pfad-Ausnahmen (#28 Fixrunde 2, B2): Eine Allowlist mit "paths" (global oder je Regel,
# [allowlist] wie [[allowlists]]) laesst Funde in passenden Dateien still fallen; die
# Kanarienprobe ueber stdin und der Selbsttest sehen das nicht. "[extend] path" zieht eine
# fremde Konfiguration nach, die hier niemand prueft. Beides blockiert. Fuer einzelne
# Testzeilen bleibt der zeilengenaue Weg (gitleaks:allow bzw. .gitleaksignore).
# Bewusst grob: Auch ein "paths =" in einem Beschreibungstext blockiert (Fehlalarm statt Luecke).
# Grenze: Die eingebaute Standardkonfiguration (useDefault) bringt eigene Pfad-Ausnahmen mit
# (hooks/README.md, "Gruen heisst geprueft"); die sieht diese Pruefung nicht.
ausnahmen() { # KONFIG
  local treffer
  treffer=$(awk -v q="'" '
    /^[[:space:]]*#/ { next }
    /^[[:space:]]*\[/ { s = $0; gsub(/[[:space:]]/, "", s); sub(/#.*/, "", s); sek = s }
    $0 ~ ("(^|[{,[:space:]])[\"" q "]?paths[\"" q "]?[[:space:]]*=") { print "  Zeile " NR ": Pfad-Ausnahme (paths)" }
    sek == "[extend]" && $0 ~ ("^[[:space:]]*[\"" q "]?path[\"" q "]?[[:space:]]*=") { print "  Zeile " NR ": [extend] path (fremde Konfiguration)" }
  ' "$1")
  [ -z "$treffer" ] || fehler "Konfiguration $1 enthaelt Pfad-Ausnahmen; Funde in passenden Dateien fielen still weg:
$treffer
Einzelne Testzeilen zeilengenau ausnehmen (gitleaks:allow, .gitleaksignore), nicht ueber Pfade."
}

kanarie() { # KONFIG
  [ -s "$1" ] || fehler "Kanarienprobe: Konfiguration $1 fehlt oder ist leer"
  ausnahmen "$1"
  local rc=0
  printf 'token = "%s" # Kanarie, erfunden\n' "$(erfunden)" \
    | gitleaks stdin --no-banner --redact --config "$1" >/dev/null 2>&1 || rc=$?
  [ "$rc" -eq 1 ] || fehler "Kanarienprobe nicht erkannt (Exit $rc): Konfiguration $1 wirkungslos (Standardregeln aus?) oder Scanner defekt"
  echo "Kanarienprobe ok: erfundener Token mit $1 erkannt"
}

selbsttest() { # KONFIG
  local probe rc=0
  probe=$(mktemp -d)
  git init -q "$probe"
  printf 'token = "%s" # ERFUNDEN, Selbsttest\n' "$(erfunden)" > "$probe/konfig.txt"
  printf 'NUR_TEXT=1\n' > "$probe/.env"
  git -C "$probe" add -f konfig.txt .env
  gitleaks git --staged --no-banner --redact --config "$1" \
    --report-format json --report-path "$probe/bericht.json" "$probe" >/dev/null 2>&1 || rc=$?
  [ "$rc" -eq 1 ] || { rm -rf "$probe"; fehler "Selbsttest: Exit $rc statt 1"; }
  # Getrennte Nachweise: Inhaltsregel fuer den Token, Pfadregel fuer .env.
  if ! jq -e 'any(.[]; .File == "konfig.txt" and .RuleID == "github-pat")' "$probe/bericht.json" >/dev/null; then
    rm -rf "$probe"; fehler "Selbsttest: erfundener Token nicht von der Inhaltsregel github-pat erkannt"
  fi
  if ! jq -e 'any(.[]; .File == ".env" and (.RuleID | startswith("geschuetzter-pfad")))' "$probe/bericht.json" >/dev/null; then
    rm -rf "$probe"; fehler "Selbsttest: .env nicht von einer Pfadregel (geschuetzter-pfad-*) erkannt"
  fi
  rm -rf "$probe"
  echo "Selbsttest ok: Token (github-pat) und .env (Pfadregel) erkannt"
}

scan() { # KONFIG EREIGNIS BASIS KOPF VORHER NACHHER
  local konfig="$1" ereignis="$2" von bis log rc=0 erwartet gescannt
  case "$ereignis" in
    pull_request) von="$3"; bis="$4" ;;
    push) von="$5"; bis="$6"; [ "$von" != 0000000000000000000000000000000000000000 ] || von="" ;;
    *) von=""; bis=$(git rev-parse HEAD) ;;
  esac
  # Flacher Klon (#28 Fixrunde 2, B1): rev-list und Scanner saehen nur die vorhandene
  # Historie; beide Zahlen stimmten, der Bereich waere trotzdem unvollstaendig.
  [ "$(git rev-parse --is-shallow-repository)" = false ] \
    || fehler "flacher Klon — vollstaendige Historie noetig (actions/checkout mit fetch-depth: 0)"
  ausnahmen "$konfig"
  [ -n "$bis" ] && git rev-parse --verify -q "$bis^{commit}" >/dev/null \
    || fehler "Kopf-Revision '$bis' fehlt im Checkout — nichts ist geprueft"
  if [ -n "$von" ] && ! git rev-parse --verify -q "$von^{commit}" >/dev/null; then
    # Force-Push oder Fork: Die Basis fehlt. Nicht leer scannen, sondern die ganze Historie
    # bis zum Kopf (mehr Arbeit, keine Luecke — weil der Klon oben als vollstaendig geprueft ist).
    echo "WARNUNG — Basis '$von' fehlt im Checkout (Force-Push/Fork?): scanne die ganze Historie bis $bis" >&2
    von=""
  fi
  local bereich="${von:+$von..}$bis"
  erwartet=$(git rev-list --count "$bereich")
  echo "Bereich: $bereich ($erwartet Commits, Merge-Diffs eingeschlossen)"
  log=$(mktemp)
  # -m: auch Merge-Commits liefern ihren Diff (Inhalte, die erst bei der Aufloesung entstehen).
  gitleaks git --no-banner --redact --config "$konfig" "--log-opts=-m $bereich" . 2>"$log" || rc=$?
  cat "$log" >&2
  gescannt=$(grep -oE '[0-9]+ commits scanned' "$log" | tail -1 | grep -oE '^[0-9]+' || true)
  rm -f "$log"
  [ "$rc" -eq 0 ] || { echo "BLOCKIERT — secret-scan: Scanner meldet Funde oder Fehler (Exit $rc)" >&2; exit 1; }
  [ "$gescannt" = "$erwartet" ] \
    || fehler "Scanner meldet ${gescannt:-keine Zahl} gescannte Commits, der Bereich hat $erwartet — Pruefung unvollstaendig"
  echo "Scan ok: $gescannt von $erwartet Commits, keine Funde"
}

[ $# -ge 1 ] || { echo "Aufruf: $0 pruefsumme|kanarie|selbsttest|scan …" >&2; exit 2; }
befehl="$1"; shift
case "$befehl" in
  pruefsumme) [ $# -eq 2 ] || exit 2; pruefsumme "$@" ;;
  kanarie) [ $# -eq 1 ] || exit 2; kanarie "$@" ;;
  selbsttest) [ $# -eq 1 ] || exit 2; selbsttest "$@" ;;
  scan) [ $# -eq 6 ] || exit 2; scan "$@" ;;
  *) echo "Unbekannter Unterbefehl: $befehl" >&2; exit 2 ;;
esac
