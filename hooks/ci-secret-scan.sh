#!/usr/bin/env bash
# Schicht 3 (hooks/README.md, "Drei Schichten"): die Logik des CI-Secret-Scans als Skript,
# damit sie lokal gegen Fixtures laeuft und Mutanten sie treffen koennen. Der Workflow
# (hooks/ci-secret-scan.yml.vorlage) ruft nur diese Unterbefehle auf.
#
#   pruefsumme DATEI SHA256      Binary gegen den fest eingetragenen SHA-256 pruefen
#   kanarie KONFIG               Konfiguration in der Positivliste (TOML-Parser, kein
#                                unbekannter Schluessel), und ein zur Laufzeit erfundener Token
#                                ueber stdin MUSS mit ihr erkannt werden (faengt leere Konfiguration,
#                                abgeschaltete Standardregeln, defekten Scanner)
#   selbsttest KONFIG            Temp-Repo mit erfundenem Token und .env: beide muessen
#                                gefunden werden, geprueft ueber Datei und Regel-ID
#   scan KONFIG EREIGNIS BASIS KOPF VORHER NACHHER
#                                neue Commits scannen, Merge-Diffs eingeschlossen (-m);
#                                flacher Klon, Grafts/Replace-Refs, fehlende Kopf-Revision,
#                                Konfiguration ausserhalb der Positivliste und zu wenig
#                                gescannte Commits sperren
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

# Positivliste der Konfiguration (#28 Fixrunde 3, B2): Ein TOML-Parser liest .gitleaks.toml;
# erlaubt ist nur die Struktur, die diese Vorlagen nutzen. Jeder andere Schluessel auf
# irgendeiner Ebene blockiert mit seinem Pfad: Allowlists (paths, commits, regexes …) nehmen
# Funde still aus, [extend] path zieht eine ungepruefte fremde Konfiguration nach. Der Parser
# normalisiert Schreibweisen (Punkt-Schluessel, Anfuehrungszeichen, Escapes), deshalb ist das
# eine Positivliste und keine Liste verbotener Schreibweisen. Wer eine eigene Inhaltsregel
# braucht, erweitert die Liste hier und im pre-commit-Hook — bewusst, im Review.
# Grenze: Die eingebaute Standardkonfiguration (useDefault) bringt eigene Pfad-Ausnahmen mit
# (hooks/README.md, "Pfad-Ausnahmen"); die sieht diese Pruefung nicht.
read -r -d '' POSITIVLISTE_PY <<'PY' || true
import re, sys, tomllib
try:
    with open(sys.argv[1], "rb") as f:
        d = tomllib.load(f)
except Exception as e:
    print("  nicht lesbar als TOML: " + (str(e).splitlines() or ["?"])[0])
    sys.exit(1)
fehler = []
for k, v in d.items():
    if k == "title":
        if not isinstance(v, str):
            fehler.append("title (kein Text)")
    elif k == "extend":
        if not isinstance(v, dict):
            fehler.append("extend (keine Tabelle)")
        else:
            fehler += ["extend." + x for x in v if x != "useDefault"]
            if v.get("useDefault") is not True:
                fehler.append("extend.useDefault (nicht true)")
    elif k == "rules":
        if not isinstance(v, list):
            fehler.append("rules (keine Liste von Tabellen)")
            continue
        for i, r in enumerate(v):
            if not isinstance(r, dict):
                fehler.append("rules[%d] (keine Tabelle)" % i)
                continue
            for x, w in r.items():
                if x not in ("id", "description", "path"):
                    fehler.append("rules[%d].%s" % (i, x))
                elif not isinstance(w, str):
                    fehler.append("rules[%d].%s (kein Text)" % (i, x))
            if "id" not in r:
                fehler.append("rules[%d]: id fehlt" % i)
            elif isinstance(r["id"], str) and not re.fullmatch(r"geschuetzter-pfad-[A-Za-z0-9._-]+", r["id"]):
                fehler.append("rules[%d].id (nur eigene IDs mit Praefix geschuetzter-pfad-; eine Standard-ID ersetzt die Standardregel)" % i)
    else:
        fehler.append(k)
if "extend" not in d:
    fehler.append("extend fehlt (verlangt: [extend] mit useDefault = true)")
for x in fehler:
    print("  " + x)
sys.exit(1 if fehler else 0)
PY
toml_python() { # erster Interpreter mit tomllib (Python >= 3.11)
  local p
  for p in python3 python3.15 python3.14 python3.13 python3.12 python3.11; do
    command -v "$p" >/dev/null 2>&1 && "$p" -I -c 'import tomllib' >/dev/null 2>&1 && { echo "$p"; return 0; }
  done
  return 1
}
konfig_pruefen() { # KONFIG
  local py treffer
  py=$(toml_python) || fehler "kein Python mit tomllib (>= 3.11) — Konfiguration $1 nicht pruefbar"
  treffer=$("$py" -I -c "$POSITIVLISTE_PY" "$1" 2>&1) || fehler "Konfiguration $1 ausserhalb der Positivliste:
$treffer
Erlaubt: title; [extend] mit genau useDefault = true; [[rules]] mit id (Praefix geschuetzter-pfad-), description, path.
Einzelne Testzeilen zeilengenau ausnehmen (Kommentar gitleaks:allow, .gitleaksignore), nicht ueber die Konfiguration."
}

kanarie() { # KONFIG
  [ -s "$1" ] || fehler "Kanarienprobe: Konfiguration $1 fehlt oder ist leer"
  konfig_pruefen "$1"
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
  # Grafts und Replace-Refs (#28 Fixrunde 3, B1): Sie aendern die Elternstruktur, die rev-list
  # und Scanner gemeinsam sehen, ohne dass der Klon flach ist (gemessen: Replace-Graft auf den
  # Kopf, rev-list 4 -> 1). Jede Quelle dafuer blockiert. Partial Clone (--filter) ist nicht
  # abgedeckt (hooks/README.md, "Bereich in der CI").
  local var
  for var in GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS; do
    ! env | grep -q "^$var=" || fehler "$var ist gesetzt — die Historie koennte veraendert gelesen werden"
  done
  [ ! -e "$(git rev-parse --git-path info/grafts)" ] \
    || fehler "Grafts vorhanden ($(git rev-parse --git-path info/grafts)) — die Historie koennte verkuerzt gelesen werden"
  [ -z "$(git replace -l)" ] \
    || fehler "Replace-Refs vorhanden (git replace -l) — die Historie koennte veraendert gelesen werden"
  konfig_pruefen "$konfig"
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
