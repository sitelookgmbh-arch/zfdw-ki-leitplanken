#!/usr/bin/env bash
# mutantenkurve.sh — zaehlt die Mutanten des Rot-Beweises an jedem Runden-Commit von U1.
#
# Statisch: Gezaehlt werden die Aufrufzeilen `mutante "…"` (Guard) und
# `werkzeug_mutante "…"` (Pruefwerkzeuge) in hooks/tests/rot-beweis.sh am jeweiligen Commit.
# Das ist die Zahl der gebauten Fassungen, nicht die Zahl der erkannten.
#
# Fehlt ein Commit, bricht das Skript mit Exit 2 ab (holen: siehe messung/historische-commits.txt).
#
# Mit --lauf fuehrt das Skript zusaetzlich den Rot-Beweis an jedem Commit in einem
# temporaeren `git worktree` aus und meldet seine Schlusszeile. Das dauert je Commit
# mehrere Minuten und haengt von der Umgebung ab (bash, git, jq, zsh, Betriebssystem).
#
# Aufruf (aus der Wurzel des Repos):
#   untersuchungen/u1-guard-haertung/messung/mutantenkurve.sh [--lauf]
# Ausgabe: CSV `punkt,commit,mutanten_guard,mutanten_werkzeug[,lauf]`.
set -uo pipefail
hier="$(cd "$(dirname "$0")" && pwd)"
repo="$(git -C "$hier" rev-parse --show-toplevel)"
runden="$hier/../rohdaten/runden.csv"
lauf=0; [ "${1:-}" = "--lauf" ] && lauf=1

# Punkte in zeitlicher Folge: Ausgangsstand, A und B (PR #25), Merge #25, C (PR #26), Merge #26.
punkte() {
  echo "Basis,e983bd6"
  # runden.csv: Spalten runde und head_geprueft per Kopfzeile (keine Kommas in den Feldern)
  spalten 'NR>1 && $r ~ /^[AB]/'
  echo "Merge #25,9e8ca17"
  spalten 'NR>1 && $r ~ /^C/'
  echo "Merge #26,3feb81d"
}

spalten() { # spalten BEDINGUNG — druckt runde,head_geprueft der passenden Zeilen
  awk -F, 'NR==1 {for (i=1;i<=NF;i++) {if ($i=="runde") r=i; if ($i=="head_geprueft") h=i}} '"$1"' {print $r "," $h}' "$runden"
}

zaehle() { # zaehle COMMIT MUSTER
  git -C "$repo" show "$1:hooks/tests/rot-beweis.sh" 2>/dev/null | /usr/bin/grep -cE "$2"
}

if [ "$lauf" = 1 ]; then echo "punkt,commit,mutanten_guard,mutanten_werkzeug,lauf"
else echo "punkt,commit,mutanten_guard,mutanten_werkzeug"; fi
punkte | while IFS=, read -r punkt commit; do
  git -C "$repo" cat-file -e "$commit^{commit}" 2>/dev/null || {
    echo "Abbruch: Commit $commit ($punkt) fehlt; holen mit messung/historische-commits.txt" >&2; exit 2; }
  g=$(zaehle "$commit" '^mutante "')
  w=$(zaehle "$commit" '^werkzeug_mutante "')
  if [ "$lauf" = 1 ]; then
    baum=$(mktemp -d)
    git -C "$repo" worktree add -q --detach "$baum/wt" "$commit" 2>/dev/null
    schluss=$(cd "$baum/wt" && bash hooks/tests/rot-beweis.sh </dev/null 2>&1 | tail -n 1)
    git -C "$repo" worktree remove --force "$baum/wt" 2>/dev/null; rm -rf "$baum"
    echo "$punkt,$commit,$g,$w,\"$schluss\""
  else
    echo "$punkt,$commit,$g,$w"
  fi
done
